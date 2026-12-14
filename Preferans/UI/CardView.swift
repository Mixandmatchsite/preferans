import SwiftUI
import CardGameUI
import PreferansEngine

public enum CardSuitDisplayOrder: String, CaseIterable, Identifiable, Sendable {
    case spadesDiamondsClubsHearts
    case clubsDiamondsSpadesHearts
    case diamondsClubsHeartsSpades
    case spadesClubsDiamondsHearts

    public var id: String { rawValue }

    public static let `default`: CardSuitDisplayOrder = .spadesDiamondsClubsHearts

    public var suits: [Suit] {
        switch self {
        case .spadesDiamondsClubsHearts:
            return [.spades, .diamonds, .clubs, .hearts]
        case .clubsDiamondsSpadesHearts:
            return [.clubs, .diamonds, .spades, .hearts]
        case .diamondsClubsHeartsSpades:
            return [.diamonds, .clubs, .hearts, .spades]
        case .spadesClubsDiamondsHearts:
            return [.spades, .clubs, .diamonds, .hearts]
        }
    }

    public var displayName: String {
        suits.map(\.symbol).joined(separator: " ")
    }

    func index(of suit: Suit) -> Int {
        suits.firstIndex(of: suit) ?? suit.rawValue
    }
}

extension Card {
    static func tableDisplayLessThan(
        _ lhs: Card,
        _ rhs: Card,
        order: CardSuitDisplayOrder = .default
    ) -> Bool {
        if lhs.suit != rhs.suit {
            return order.index(of: lhs.suit) < order.index(of: rhs.suit)
        }
        return lhs.rank < rhs.rank
    }
}

extension Array where Element == Card {
    func sortedForTableDisplay(order: CardSuitDisplayOrder = .default) -> [Card] {
        sorted { Card.tableDisplayLessThan($0, $1, order: order) }
    }
}

extension Array where Element == ProjectedCard {
    func sortedForTableDisplay(order: CardSuitDisplayOrder = .default) -> [ProjectedCard] {
        sorted { lhs, rhs in
            switch (lhs.knownCard, rhs.knownCard) {
            case let (left?, right?):
                return Card.tableDisplayLessThan(left, right, order: order)
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return false
            }
        }
    }
}

/// One rendering path for previews, hands, tricks and the prikup.
public struct CardView: View {
    public typealias Size = PlayingCardSize
    @Environment(\.deckFace) private var face
    @Environment(\.deckBack) private var back
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public var card: ProjectedCard
    public var isPlayable: Bool
    public var isSelected: Bool
    /// True when this card came from the prikup and is being displayed inside
    /// the declarer's hand fan during discard. Drives a "P" corner badge so
    /// the user can tell their original 10 cards from the 2 prikup additions.
    public var isTalon: Bool
    public var size: Size
    /// Region the card is rendered in. Drives the accessibility identifier
    /// so the same card description in different regions (hand vs talon vs
    /// trick) is uniquely addressable.
    public var region: UIIdentifiers.CardRegion?
    /// Position of the card in its row, used to disambiguate hidden cards
    /// in a defender's hand.
    public var indexInRow: Int

    public init(
        card: ProjectedCard,
        isPlayable: Bool = false,
        isSelected: Bool = false,
        isTalon: Bool = false,
        size: Size = .standard,
        region: UIIdentifiers.CardRegion? = nil,
        indexInRow: Int = 0
    ) {
        self.card = card
        self.isPlayable = isPlayable
        self.isSelected = isSelected
        self.isTalon = isTalon
        self.size = size
        self.region = region
        self.indexInRow = indexInRow
    }

    public var body: some View {
        if card.knownCard == nil ? back == .theme : face == .classic {
            PlayingCardView(
                card.playingCardContent,
                size: size,
                isPlayable: isPlayable,
                isSelected: isSelected,
                isInteractive: true,
                accessibilityID: identifier,
                hiddenAccessibilityLabel: Text(verbatim: card.description)
            ) {
                if isTalon { PrikupBadge() }
            }
        } else {
            DeckArtwork(card: card, size: size, isSelected: isSelected)
                .overlay(alignment: .topTrailing) { if isTalon { PrikupBadge() } }
                .shadow(color: .black.opacity(isPlayable ? 0.30 : 0.10), radius: isPlayable ? 6 : 2, y: isPlayable ? 3 : 1)
                .scaleEffect(isSelected ? 1.10 : 1)
                .offset(y: isSelected ? -8 : (isPlayable ? -3 : 0))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: card.description))
                .accessibilityIdentifier(identifier)
                .accessibilityAddTraits(.isButton)
                .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.78), value: isSelected)
        }
    }

    private var identifier: String {
        guard let region else { return "" }
        if let known = card.knownCard {
            return UIIdentifiers.card(known, in: region)
        }
        if case let .hand(seat) = region {
            return UIIdentifiers.hiddenCard(in: seat, index: indexInRow)
        }
        return ""
    }
}

/// The "P" corner badge on cards just taken from the prikup.
struct PrikupBadge: View {
    var body: some View {
        CornerBadge(Text("badge.prikup"), accessibilityLabel: Text("From the prikup"))
    }
}

extension Card {
    /// The printed face: rank and suit glyphs, red for hearts and diamonds,
    /// spoken as the card's description ("A♠").
    var playingCardFace: PlayingCardFace {
        PlayingCardFace(
            rank: rank.symbol,
            suitSymbol: suit.symbol,
            ink: suit == .hearts || suit == .diamonds ? .red : .black,
            accessibilityLabel: description
        )
    }
}

extension ProjectedCard {
    var playingCardContent: PlayingCardContent {
        knownCard.map { .face($0.playingCardFace) } ?? .back
    }
}
