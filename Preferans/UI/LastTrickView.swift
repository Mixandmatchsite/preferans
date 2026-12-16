import SwiftUI
import CardGameUI
import PreferansEngine

struct LastTrickView: View {
    @Environment(\.tableTheme) private var theme

    var projection: PlayerGameProjection
    var trick: Trick
    var number: Int? = nil

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("\(projection.displayName(for: trick.winner)) won")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(theme.accentStrong)
                    .multilineTextAlignment(.center)
                if let number {
                    HStack {
                        Text("Trick")
                        Text(verbatim: String(number))
                        Text(verbatim: "·")
                        Text("\(projection.displayName(for: trick.leader)) led")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.textSecondary)
                } else {
                    EyebrowLabel(Text("Last trick"), tone: .secondary, weight: .bold, tracking: 1.1)
                }
            }
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(Array(trick.tablePlays.enumerated()), id: \.offset) { _, play in
                    trickPlayColumn(play)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 18)
        .feltSurface(.card, radius: TableTheme.Radius.md)
    }

    private func trickPlayColumn(_ play: CardPlay) -> some View {
        let isWinner = play.player == trick.winner
        return VStack(spacing: 8) {
            CardView(
                card: .known(play.card),
                size: trick.talonLead == nil ? .standard : .compact,
                region: .trick(seat: play.player)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(isWinner ? theme.accentStrong.opacity(0.95) : .clear,
                                  lineWidth: isWinner ? 2 : 0)
            )
            .shadow(color: isWinner ? theme.accentStrong.opacity(0.45) : .clear,
                    radius: isWinner ? 12 : 0)
            Text(projection.displayName(for: play.player))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isWinner ? theme.accentStrong : theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.62)
        }
    }
}
