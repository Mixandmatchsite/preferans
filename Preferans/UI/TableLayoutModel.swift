import SwiftUI
import CardGameUI
import PreferansEngine

/// Resolves the table composition from both device idiom and size classes.
/// An iPad in a narrow Split View can report a compact horizontal size class,
/// but it must still keep the tablet table/scoreboard composition rather than
/// silently switching to the phone UI.
typealias ProjectionGameLayoutPolicy = TableComposition

/// Extra space reclaimed by closing the iPad score panel during play.
struct WideHandLayout: Equatable {
    let viewerScale: CGFloat
    let opponentScale: CGFloat

    init?(size: CGSize) {
        guard size.width >= 900, size.height >= 660 else { return nil }
        let card = CardView.Size.large.dimensions
        viewerScale = min(1.85, size.width * 0.091 / card.width, size.height * 0.20 / card.height)
        opponentScale = min(1.4, size.width * 0.076 / card.width, size.height * 0.16 / card.height)
    }

    func opponentFrame(left: Bool, in bounds: CGSize) -> CGRect {
        // Reserve the middle of the felt for the current trick, even when
        // just one opponent has exposed cards.
        let width = bounds.width * 0.36
        let height = min(bounds.height, 96 + 1.45 * CardFanLayout.height(
            cardHeight: CardView.Size.large.dimensions.height * opponentScale
        ))
        return CGRect(x: bounds.width * (left ? 0.04 : 0.60),
                      y: max(0, bounds.height * 0.35 - height / 2),
                      width: width, height: height)
    }
}

extension EnvironmentValues {
    @Entry var wideHandLayout: WideHandLayout? = nil
}

/// Preferans's seat ring over the shared `SeatRingLayout`: slots keep the
/// opponent's full `SeatProjection`, and a seat counts as open when any of its
/// cards is face up.
public struct TableLayoutModel: Equatable {
    /// Width allocation for the persistent iPad score sheet.
    public typealias RegularSplit = TabletSidebarSplit
    public typealias SlotKind = SeatRingLayout.SlotKind

    public struct OpponentSlot: Equatable, Identifiable {
        public var seat: SeatProjection
        public var position: CGPoint
        public var orientation: OpponentSeatView.Orientation
        public var kind: SlotKind
        public var id: PlayerID { seat.player }
    }

    public var bounds: CGSize

    public init(bounds: CGSize) {
        self.bounds = bounds
    }

    private var ring: SeatRingLayout {
        SeatRingLayout(bounds: bounds)
    }

    public var playAreaSize: CGSize {
        ring.playAreaSize
    }

    public var playAreaPosition: CGPoint {
        ring.playAreaPosition
    }

    /// Whist and defender-mode decisions leave the center felt empty, so
    /// their potentially two-line bot explanation can sit lower without
    /// colliding with an opponent fan. Prikup and trick play reserve that
    /// lower lane for cards and keep the banner above their center panel.
    public func bannerPosition(centerIsAvailable: Bool) -> CGPoint {
        ring.bannerPosition(centerIsAvailable: centerIsAvailable)
    }

    /// Returns the play-area frame for the current opponents. When at
    /// least one opponent has an open hand the play area shrinks and
    /// drifts down so the taller fan above doesn't overlap the trick.
    public func playArea(for opponents: [SeatProjection]) -> (size: CGSize, position: CGPoint) {
        ring.playArea(for: opponents.map(Self.ringOpponent))
    }

    public func opponentSlots(opponents: [SeatProjection]) -> [OpponentSlot] {
        // The ring returns one slot per opponent, in input order.
        zip(opponents, ring.slots(for: opponents.map(Self.ringOpponent))).map { seat, slot in
            OpponentSlot(seat: seat, position: slot.position, orientation: slot.orientation, kind: slot.kind)
        }
    }

    public func slotFrameSize(for slot: OpponentSlot) -> CGSize {
        ring.slotFrameSize(for: SeatRingLayout.Slot(
            id: slot.seat.player,
            position: slot.position,
            orientation: slot.orientation,
            kind: slot.kind,
            isOpen: Self.isOpen(slot.seat)
        ))
    }

    private static func ringOpponent(_ seat: SeatProjection) -> SeatRingOpponent<PlayerID> {
        SeatRingOpponent(id: seat.player, isOpen: isOpen(seat))
    }

    private static func isOpen(_ seat: SeatProjection) -> Bool {
        seat.hand.contains { $0.knownCard != nil }
    }

    /// Opponent order for a viewer-relative table where the viewer's hand
    /// stays at the bottom: first item is the next seat clockwise, then the
    /// order continues around the table.
    public static func clockwiseOpponents(
        players: [PlayerID],
        viewer: PlayerID
    ) -> [PlayerID] {
        SeatRingLayout.clockwiseOpponents(players: players, viewer: viewer)
    }

    public static func trickOffset(
        for player: PlayerID,
        viewer: PlayerID,
        opponents: [PlayerID],
        cardSize: CardView.Size = .standard
    ) -> CGSize {
        TrickLayout.offset(for: player, viewer: viewer, opponents: opponents, cardSize: cardSize)
    }
}

/// Card scale for hands whose rank and suit are meant to be read by the
/// viewer; see `ReadableCardScale`. Hidden opponent piles keep their own
/// tighter sizing because they are decorative.
enum TableHandCardSizePolicy {
    static func readableSize(
        isPadDevice: Bool,
        horizontalSizeClass: UserInterfaceSizeClass?
    ) -> CardView.Size {
        ReadableCardScale.readable(isPadDevice: isPadDevice, horizontalSizeClass: horizontalSizeClass)
    }
}

extension PlayerGameProjection {
    var tableClockwiseOpponentSeats: [SeatProjection] {
        let seatsByPlayer = Dictionary(
            seats.map { ($0.player, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var orderedSeats = TableLayoutModel
            .clockwiseOpponents(players: players, viewer: viewer)
            .compactMap { seatsByPlayer[$0] }
        var seen = Set(orderedSeats.map(\.player))

        for seat in seats where seat.player != viewer && !seen.contains(seat.player) {
            orderedSeats.append(seat)
            seen.insert(seat.player)
        }

        return orderedSeats
    }

    var tableClockwiseAuctionSeats: [SeatProjection] {
        let opponents = tableClockwiseOpponentSeats.filter { $0.role != .sittingOut }
        guard let viewerSeat = seats.first(where: {
            $0.player == viewer && $0.role != .sittingOut
        }) else {
            return opponents
        }

        guard opponents.count == 2 else {
            return [viewerSeat] + opponents
        }

        return [opponents[0], viewerSeat, opponents[1]]
    }
}
