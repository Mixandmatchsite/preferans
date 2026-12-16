import SwiftUI
import CardGameUI
import PreferansEngine

/// Renders a player's hand as an overlapping fan that always fits the
/// available width — no horizontal scrolling. Cards overlap when the
/// hand is wide; selecting/playable cards rise above the fan.
///
/// Keep the shared fan geometry and gesture thresholds, but render each
/// position through the same deck-aware CardView as the rest of the table.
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
    private let scale: CGFloat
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
        scale: CGFloat = 1,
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
        self.scale = scale
        self.animationNamespace = animationNamespace
        self.onTap = onTap
        self.onDoubleTap = onDoubleTap
        self.onDragEnded = onDragEnded
    }

    @Environment(\.tableTheme) private var theme
    @GestureState private var drag: (card: Card, translation: CGSize)?

    private struct Slot: Identifiable {
        enum ID: Hashable { case visible(Card), hidden(Int) }
        let index: Int
        let card: ProjectedCard
        var id: ID { card.knownCard.map(ID.visible) ?? .hidden(index) }
    }

    public var body: some View {
        let base = size.dimensions(for: theme.cards)
        let dim = CGSize(width: base.width * scale, height: base.height * scale)
        let height = CardFanLayout.height(cardHeight: dim.height)
        let slots = cards.enumerated().map { Slot(index: $0.offset, card: $0.element) }
        GeometryReader { geo in
            let step = CardFanLayout.stepWidth(available: geo.size.width, cardWidth: dim.width, count: cards.count)
            let start = CardFanLayout.leadingInset(available: geo.size.width, step: step,
                                                   cardWidth: dim.width, count: cards.count)
            ZStack(alignment: .topLeading) {
                ForEach(slots) { slot in
                    let known = slot.card.knownCard
                    let raised = known.map { selectedCards.contains($0) || playableCards.contains($0) } ?? false
                    let dragging = known.map { drag?.card == $0 } ?? false
                    cell(slot, dim: dim, step: step, dragging: dragging)
                        .offset(x: start + CGFloat(slot.index) * step)
                        .zIndex(CardFanLayout.zIndex(index: slot.index, isDragging: dragging, isRaised: raised))
                }
            }
            .frame(width: geo.size.width, height: height, alignment: .topLeading)
        }
        .frame(height: height)
    }

    private func cell(_ slot: Slot, dim: CGSize, step: CGFloat, dragging: Bool) -> some View {
        let card = slot.card.knownCard
        let playable = card.map(playableCards.contains) ?? false
        let talon = card.map(talonCards.contains) ?? false
        let region: UIIdentifiers.CardRegion = talon ? .discardSelect : .hand(seat: seat)
        let opacity = CardFanLayout.restingOpacity(anyPlayable: !playableCards.isEmpty,
                                                   isIdentified: card != nil, isPlayable: playable)
        let print = CardView(card: slot.card, isPlayable: playable, isSelected: card.map(selectedCards.contains) ?? false,
                             isTalon: talon, size: size, region: region, indexInRow: slot.index)
            .scaleEffect(scale)
            .frame(width: dim.width, height: dim.height)
        return ZStack(alignment: .topLeading) {
            Group {
                if let card, let animationNamespace, talonCards.isEmpty {
                    print.matchedGeometryEffect(id: card, in: animationNamespace)
                } else {
                    print
                }
            }
            .opacity(dragging ? opacity * CardFanLayout.dragSourceOpacity : opacity)
            .accessibilityHidden(card != nil && onTap != nil)
            .allowsHitTesting(false)

            if dragging, let drag {
                print.offset(drag.translation).opacity(opacity)
                    .accessibilityHidden(true).allowsHitTesting(false)
                    .transaction { $0.animation = nil }
            }
            if let card, let onTap {
                Button { onTap(card) } label: {
                    Color.clear
                        .frame(width: CardFanLayout.tapTargetWidth(index: slot.index, count: cards.count,
                                                                   step: step, cardWidth: dim.width), height: dim.height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(UIIdentifiers.card(card, in: region))
                .accessibilityLabel(Text(verbatim: card.description))
                .accessibilityValue(playable ? Text("Playable") : Text("Not playable"))
                .simultaneousGesture(TapGesture(count: 2).onEnded { onDoubleTap?(card) })
                .simultaneousGesture(DragGesture(minimumDistance: CardFanLayout.dragMinimumDistance)
                    .updating($drag) { value, state, _ in state = (card, value.translation) }
                    .onEnded { value in
                        if CardFanLayout.isIntentionalDrop(value.translation) { onDragEnded?(card) }
                    })
            }
        }
    }
}
