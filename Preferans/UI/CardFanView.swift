import SwiftUI
import CardGameUI
import PreferansEngine

/// Renders a player's hand as an overlapping fan that always fits the
/// available width — no horizontal scrolling. Cards overlap when the
/// hand is wide; selecting/playable cards rise above the fan.
///
/// The shared `CardGameUI.CardFanView` draws and drives the fan; this view
/// supplies Preferans's card identifiers and the prikup badge.
public struct CardFanView: View {
    public var cards: [ProjectedCard]
    public var playableCards: Set<Card>
    public var selectedCards: Set<Card>
    /// Cards in the fan that originated from the prikup (the declarer just
    /// took them and is choosing what to discard). Rendered with a tinted
    /// border / "P" badge so the user can tell hand from prikup at a glance.
    public var talonCards: Set<Card>
    public var seat: PlayerID
    public var size: CardView.Size
    /// Geometry namespace shared with the table so hand → trick movement
    /// can animate via matchedGeometryEffect. Disabled during the talon-
    /// merge to avoid SwiftUI keeping multiple geometry copies alive.
    public var animationNamespace: Namespace.ID?
    public var onTap: ((Card) -> Void)?
    public var onDoubleTap: ((Card) -> Void)?
    public var onDragEnded: ((Card) -> Void)?

    public init(
        cards: [ProjectedCard],
        playableCards: Set<Card> = [],
        selectedCards: Set<Card> = [],
        talonCards: Set<Card> = [],
        seat: PlayerID,
        size: CardView.Size = .standard,
        animationNamespace: Namespace.ID? = nil,
        onTap: ((Card) -> Void)? = nil,
        onDoubleTap: ((Card) -> Void)? = nil,
        onDragEnded: ((Card) -> Void)? = nil
    ) {
        self.cards = cards
        self.playableCards = playableCards
        self.selectedCards = selectedCards
        self.talonCards = talonCards
        self.seat = seat
        self.size = size
        self.animationNamespace = animationNamespace
        self.onTap = onTap
        self.onDoubleTap = onDoubleTap
        self.onDragEnded = onDragEnded
    }

    public var body: some View {
        let seat = seat
        CardGameUI.CardFanView(
            cards: cards.map { FanCard(id: $0.knownCard, content: $0.playingCardContent) },
            size: size,
            playable: playableCards,
            selected: selectedCards,
            badged: talonCards,
            accessibilityID: { card, index, isBadged in
                guard let card else { return UIIdentifiers.hiddenCard(in: seat, index: index) }
                return UIIdentifiers.card(card, in: isBadged ? .discardSelect : .hand(seat: seat))
            },
            playableValue: Text("Playable"),
            notPlayableValue: Text("Not playable"),
            hiddenAccessibilityLabel: Text(verbatim: ProjectedCard.hidden.description),
            animationNamespace: animationNamespace,
            onTap: onTap,
            onDoubleTap: onDoubleTap,
            onDragEnded: onDragEnded
        ) { _ in
            PrikupBadge()
        }
    }
}
