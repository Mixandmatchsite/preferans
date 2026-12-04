import Dependencies
import SwiftUI
import CardGameUI
import PreferansEngine

/// Transient toast pinned to the felt's optical center. Fires whenever the
/// most recent banner-worthy action changes, fades after a short hold so
/// it doesn't camp on top of the trick area. The persistent per-seat badge
/// (`OpponentSeatView` / viewer name plate) handles "what did X do?"
/// look-up; this view handles "something just happened — look here".
///
/// Lifecycle and chrome come from the shared `CenterToast`; this view adds
/// the action line and the matching bot insight.
public struct CenterActionBanner: View {
    @Environment(\.tableTheme) private var theme
    @Dependency(\.continuousClock) private var clock

    public var action: RecentAction?
    public var insight: BotDecisionExplanation?
    public var displayName: (PlayerID) -> String

    /// How long the toast stays at full opacity before fading. The user's
    /// eyes need ~0.3s to land on it; 1.4s gives them time to read without
    /// hiding the trick area for too long. A matching bot explanation holds
    /// for 2.8s instead.
    public var holdDuration: Duration = .milliseconds(1400)

    public init(
        action: RecentAction?,
        insight: BotDecisionExplanation? = nil,
        displayName: @escaping (PlayerID) -> String,
        holdDuration: Duration = .milliseconds(1400)
    ) {
        self.action = action
        self.insight = insight
        self.displayName = displayName
        self.holdDuration = holdDuration
    }

    public var body: some View {
        CenterToast(
            action,
            hold: { matchingInsight(for: $0) == nil ? holdDuration : .milliseconds(2800) },
            clock: clock,
            accessibilityID: UIIdentifiers.actionBanner
        ) { action in
            pill(for: action)
        }
    }

    private func pill(for action: RecentAction) -> some View {
        VStack(alignment: .leading, spacing: matchingInsight(for: action) == nil ? 0 : 7) {
            HStack(spacing: 8) {
                Text(displayName(action.player))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text("·")
                    .font(.headline)
                    .foregroundStyle(theme.textMuted)
                action.label.glyph(emphasis: .banner)
                    .font(.title3.weight(.bold))
            }

            if let insight = matchingInsight(for: action) {
                Divider().overlay(theme.accent.opacity(0.28))
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(theme.accentStrong)
                    Text(insight.rationale.label)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(UIIdentifiers.botInsightBanner)
            }
        }
    }

    private func matchingInsight(for action: RecentAction) -> BotDecisionExplanation? {
        guard let insight,
              insight.actor == action.player,
              insight.rationale.category == action.label.botDecisionCategory else {
            return nil
        }
        return insight
    }
}

private extension RecentAction.Label {
    var botDecisionCategory: BotDecisionCategory {
        switch self {
        case .bid, .pass:
            return .auction
        case .declared, .withoutThree:
            return .contract
        case .discarded:
            return .discard
        case .whist, .halfWhist, .whistPass:
            return .whist
        case .defenderMode:
            return .defenderMode
        }
    }
}
