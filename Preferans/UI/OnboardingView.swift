import SwiftUI
import CardGameUI
import PreferansEngine

struct RootLaunchView: View {
    @Binding var pendingInvite: URL?
    @State private var openedInvite = false
    @StateObject private var lobbyModel = LobbyViewModel()
    @ObservedObject private var analytics = AppAnalytics.shared

    var body: some View {
        FirstLaunchGate(
            completedKey: SettingsKeys.firstLaunchOnboardingCompleted,
            policy: TestHarness.firstLaunchPolicy(),
            bypass: openedInvite
        ) { complete in
            OnboardingView(onComplete: complete)
        } main: { outcome in
            // "Explore Club" opens the lobby on the Club sheet, unless an
            // invite link has since taken over.
            if analytics.shouldAsk {
                AnalyticsConsentView { analytics.setAllowed($0) }
            } else {
                LobbyView(viewModel: lobbyModel, startInClub: outcome == .secondary && !openedInvite)
            }
        }
        .onChange(of: pendingInvite, initial: true) { _, url in
            guard let url else { return }
            pendingInvite = nil
            openInvite(url)
        }
    }

    private func openInvite(_ url: URL) {
        guard lobbyModel.handleInviteURL(url) else { return }
        openedInvite = true
    }
}

/// The Preferans tour on the shared pager: five slides, "Play with bots" to
/// finish, "Explore Club" as the secondary outcome.
struct OnboardingView: View {
    let onComplete: (OnboardingOutcome) -> Void

    var body: some View {
        OnboardingPager(
            pages: OnboardingSlide.sampleSlides.map(\.page),
            style: .card,
            strings: OnboardingStrings(
                skip: Text("Skip"),
                next: Text("Continue"),
                finish: Text("Play with bots"),
                secondary: Text("Explore Club")
            ),
            ids: OnboardingIDs(
                screen: UIIdentifiers.screenOnboarding,
                skip: UIIdentifiers.onboardingSkip,
                next: UIIdentifiers.onboardingContinue,
                finish: UIIdentifiers.onboardingContinue,
                secondary: "onboarding.exploreClub",
                pagePrefix: "onboarding.slide.",
                titlePrefix: "onboarding.title.",
                descriptionPrefix: "onboarding.description."
            ),
            onComplete: onComplete
        ) {
            Text("Preferans")
        } illustration: { kind in
            OnboardingIllustration(kind: kind)
        }
    }
}

private struct OnboardingSlide: Equatable {
    enum Illustration: Hashable {
        case cards
        case table
        case invite
        case scoring
        case club
    }

    let title: String
    let subtitle: String
    let illustration: Illustration

    var page: OnboardingPage<Illustration> {
        OnboardingPage(
            id: illustration,
            title: Text(LocalizedStringKey(title)),
            subtitle: Text(LocalizedStringKey(subtitle)),
            // The Club emblem needs less room than the scene illustrations.
            illustrationHeight: illustration == .club ? 145 : nil
        )
    }

    static let sampleSlides: [OnboardingSlide] = [
        .init(
            title: "Classic Preferans, made readable",
            subtitle: "Large cards, clean bids, and a table layout tuned for phones and iPad.",
            illustration: .cards
        ),
        .init(
            title: "Play a full hand",
            subtitle: "Bid, take the talon, discard manually, choose whists, and finish with score calculation.",
            illustration: .table
        ),
        .init(
            title: "Invite friends by room code",
            subtitle: "Create an online room, share the code, and let friends join the same table.",
            illustration: .invite
        ),
        .init(
            title: "Track the pulka",
            subtitle: "Vienna, Prague, and Berlin conventions with automatic scoring.",
            illustration: .scoring
        ),
        .init(
            title: "Preferans Club",
            subtitle: "Play offline with bots for free and get five free online pulkas a month. Club unlocks unlimited online play for the whole table. See your local price when subscriptions are available.",
            illustration: .club
        )
    ]
}

private struct OnboardingIllustration: View {
    @Environment(\.tableTheme) private var theme

    let kind: OnboardingSlide.Illustration

    /// The pager draws the rounded plate behind this art.
    var body: some View {
        ZStack {
            switch kind {
            case .cards:
                CardsIllustration()
            case .table:
                TableIllustration()
            case .invite:
                InviteIllustration()
            case .scoring:
                ScoringIllustration()
            case .club:
                Image(systemName: "crown.fill")
                    .font(.system(size: 52, weight: .medium))
                    .foregroundStyle(theme.accentStrong)
            }
        }
    }
}

private struct CardsIllustration: View {
    var body: some View {
        ZStack {
            ForEach(0..<5, id: \.self) { index in
                PremiumCard(rank: ["A", "K", "Q", "J", "10"][index], suit: ["♥", "♠", "♦", "♣", "♥"][index])
                    .frame(width: 88, height: 132)
                    .rotationEffect(.degrees(Double(index - 2) * 9))
                    .offset(x: CGFloat(index - 2) * 42, y: abs(CGFloat(index - 2)) * 12)
            }
        }
    }
}

private struct TableIllustration: View {
    @Environment(\.tableTheme) private var theme

    var body: some View {
        ZStack {
            Ellipse()
                .fill(theme.backgroundMid)
                .frame(width: 260, height: 172)
                .overlay(Ellipse().stroke(theme.accent.opacity(0.48), lineWidth: 2))

            Image(systemName: "suit.spade.fill")
                .font(.system(size: 48, weight: .black))
                .foregroundStyle(theme.accent)

            ForEach(0..<3, id: \.self) { index in
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(theme.panel)
                    .frame(width: 76, height: 34)
                    .overlay(Text(["You", "Mila", "Leo"][index]).font(.system(size: 12, weight: .bold)).foregroundStyle(theme.textPrimary))
                    .offset(x: [0, -96, 96][index], y: [92, -68, -68][index])
            }
        }
    }
}

private struct InviteIllustration: View {
    @Environment(\.tableTheme) private var theme

    var body: some View {
        VStack(spacing: 22) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(theme.panel)
                .frame(width: 230, height: 86)
                .overlay(
                    VStack(spacing: 6) {
                        Text("ROOM CODE")
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(theme.textSecondary)
                        Text("5E5B83")
                            .font(.system(size: 33, weight: .heavy, design: .rounded))
                            .foregroundStyle(theme.textPrimary)
                    }
                )

            HStack(spacing: 16) {
                ForEach(["person.fill", "link", "person.2.fill"], id: \.self) { icon in
                    Circle()
                        .fill(theme.accent)
                        .frame(width: 58, height: 58)
                        .overlay(Image(systemName: icon).font(.system(size: 22, weight: .bold)).foregroundStyle(theme.textPrimary))
                }
            }
        }
    }
}

private struct ScoringIllustration: View {
    @Environment(\.tableTheme) private var theme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(theme.panel)
                .frame(width: 238, height: 182)

            VStack(spacing: 16) {
                Text("PULKA")
                    .font(.system(size: 15, weight: .black))
                    .foregroundStyle(theme.textSecondary)

                HStack(spacing: 18) {
                    ForEach([("You", "10"), ("Mila", "6"), ("Leo", "8")], id: \.0) { player, score in
                        VStack(spacing: 8) {
                            Text(score)
                                .font(.system(size: 30, weight: .heavy, design: .rounded))
                                .foregroundStyle(theme.textPrimary)
                            Text(player)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(theme.textSecondary)
                        }
                    }
                }

                Capsule()
                    .fill(theme.error)
                    .frame(width: 156, height: 10)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(theme.accent)
                            .frame(width: 98, height: 10)
                    }
            }
        }
    }
}

private struct PremiumCard: View {
    @Environment(\.tableTheme) private var theme

    let rank: String
    let suit: String

    private var isRed: Bool {
        suit == "♥" || suit == "♦"
    }

    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(.white)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(.black.opacity(0.08), lineWidth: 1)
            )
            .overlay(alignment: .topLeading) {
                VStack(spacing: 1) {
                    Text(rank)
                    Text(suit)
                }
                .font(.system(size: 15, weight: .heavy, design: theme.style.titleDesign))
                .foregroundStyle(isRed ? Color(red: 0.72, green: 0.10, blue: 0.09) : Color(red: 0.05, green: 0.07, blue: 0.07))
                .padding(9)
            }
            .overlay {
                Text(suit)
                    .font(.system(size: 34, weight: .black))
                    .foregroundStyle(isRed ? Color(red: 0.72, green: 0.10, blue: 0.09).opacity(0.92) : Color(red: 0.05, green: 0.07, blue: 0.07).opacity(0.92))
            }
            .shadow(color: .black.opacity(0.22), radius: 16, y: 10)
    }
}

#Preview {
    OnboardingView { _ in }
}
