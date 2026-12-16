import SwiftUI
import CardGameUI
import PreferansEngine

extension DealResult {
    var shouldRevealCards: Bool {
        initialHands?.isEmpty == false && (!completedTricks.isEmpty || settlement != nil)
    }

    var reviewTalon: [Card] {
        if let exchange { return exchange.talon }
        guard let initialHands else { return [] }
        return Self.missingPair(from: initialHands.values.flatMap { $0 })
    }

    var reviewDiscard: [Card] {
        if let exchange { return exchange.discard }
        // Older servers only sent the opening hands and actual plays.
        // Never mistake unplayed cards or an all-pass talon for a discard.
        guard completedTricks.count == 10 else { return [] }
        switch kind {
        case .game, .misere:
            return Self.missingPair(from: completedTricks.flatMap(\.plays).map(\.card))
        default: return []
        }
    }

    private static func missingPair(from cards: [Card]) -> [Card] {
        let known = Set(cards)
        guard cards.count == 30, known.count == 30 else { return [] }
        return Deck.standard32.filter { !known.contains($0) }
    }
}

/// This step is local to the result phase. Reading the cards never sends
/// a next-deal action or changes another player's screen.
struct DealReveal<Score: View>: View {
    let result: DealResult
    let projection: PlayerGameProjection
    let order: CardSuitDisplayOrder
    @ViewBuilder let score: () -> Score
    @State private var reviewed = false

    var body: some View {
        if reviewed || !result.shouldRevealCards {
            score()
        } else {
            VStack(spacing: 8) {
                EyebrowLabel(Text("Opening hands"), tone: .accentStrong, weight: .bold, tracking: 1.4)
                    .padding(.top, 12)
                ScrollView {
                    DealCards(result: result, projection: projection, order: order)
                }
                Button {
                    reviewed = true
                } label: {
                    Label("Show result", systemImage: "list.number")
                        .frame(maxWidth: 320)
                }
                .buttonStyle(.feltPrimary)
                .padding(.horizontal)
                .padding(.bottom, 8)
                .accessibilityIdentifier(UIIdentifiers.dealShowResult)
            }
            .feltBackground()
        }
    }
}

struct DealDetailsButton: View {
    let result: DealResult
    let projection: PlayerGameProjection
    let order: CardSuitDisplayOrder
    @State private var presented = false
    @State private var history = false

    var body: some View {
        if result.initialHands?.isEmpty == false || !result.completedTricks.isEmpty {
            Button {
                history = result.initialHands?.isEmpty != false
                presented = true
            } label: {
                Label("Deal details", systemImage: "list.bullet.rectangle")
                    .frame(maxWidth: 220)
            }
            .buttonStyle(.feltSecondary)
            .accessibilityIdentifier(UIIdentifiers.dealInitialHandsToggle)
            .sheet(isPresented: $presented) {
                TableSheet(title: Text("Deal details"), doneTitle: Text("Done"),
                           onDone: { presented = false }, doneID: UIIdentifiers.buttonDismissSheet) {
                    VStack(spacing: 8) {
                        if result.initialHands?.isEmpty == false && !result.completedTricks.isEmpty {
                            Picker("Deal details", selection: $history) {
                                Text("Opening hands").tag(false)
                                Text("Trick history").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .padding(.horizontal)
                            .accessibilityIdentifier(UIIdentifiers.dealTrickHistory)
                        }
                        ScrollView {
                            if history {
                                LazyVStack(spacing: 12) {
                                    ForEach(Array(result.completedTricks.enumerated()), id: \.offset) { index, trick in
                                        LastTrickView(projection: projection, trick: trick, number: index + 1)
                                            .accessibilityElement(children: .contain)
                                            .accessibilityIdentifier("dealResult.trick.\(index + 1)")
                                    }
                                    if result.settlement != nil {
                                        Text("Remaining tricks agreed")
                                    }
                                }
                                .padding()
                            } else {
                                DealCards(result: result, projection: projection, order: order)
                            }
                        }
                        .id(history)
                    }
                }
            }
        }
    }
}

private struct DealCards: View {
    @Environment(\.tableTheme) private var theme
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.dynamicTypeSize) private var typeSize
    let result: DealResult
    let projection: PlayerGameProjection
    let order: CardSuitDisplayOrder

    var body: some View {
        let declarer = result.exchange?.declarer ?? DealSummaryPresentation.declarer(in: result.kind)
        VStack(spacing: 10) {
            if !result.reviewTalon.isEmpty || !result.reviewDiscard.isEmpty {
                let columns = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10))
                                                          : AnyLayout(HStackLayout(spacing: 10))
                columns {
                    pair(Text("Prikup"), cards: result.reviewTalon, region: .talon)
                    pair(Text("Discard"), cards: result.reviewDiscard, region: .discard)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier(UIIdentifiers.dealDiscard)
                }
            }
            ForEach(result.activePlayers, id: \.self) { player in
                if let hand = result.initialHands?[player] {
                    VStack(spacing: 4) {
                        HStack {
                            Text(verbatim: projection.displayName(for: player))
                                .font(.headline)
                            if player == declarer {
                                Text("Declarer")
                                    .font(.caption.bold())
                                    .foregroundStyle(theme.accentStrong)
                            }
                        }
                        let rows = typeSize.isAccessibilitySize
                            ? DealSummaryPresentation.openingHandRows(hand, order: order)
                            : [hand.sortedForTableDisplay(order: order)]
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                            CardFanView(cards: row.map(ProjectedCard.known), playableCards: [],
                                        selectedCards: [], seat: player, size: width == .regular ? .large : .standard)
                        }
                    }
                    .padding(8)
                    .feltSurface(.card, radius: TableTheme.Radius.md)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(UIIdentifiers.dealInitialHand(player))
                }
            }
        }
        .foregroundStyle(theme.textPrimary)
        .frame(maxWidth: 760)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func pair(_ title: Text, cards: [Card], region: UIIdentifiers.CardRegion) -> some View {
        if !cards.isEmpty {
            VStack(spacing: 5) {
                title.font(.subheadline.bold()).foregroundStyle(theme.accentStrong)
                HStack(spacing: 4) {
                    ForEach(cards, id: \.self) { card in
                        CardView(card: .known(card), size: width == .regular ? .standard : .compact, region: region)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .feltSurface(.card, radius: TableTheme.Radius.md)
        }
    }
}
