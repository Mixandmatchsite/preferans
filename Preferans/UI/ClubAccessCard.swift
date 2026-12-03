import SwiftUI
import CardGameUI
import StoreKit

struct ClubOfferScreen: View {
    @ObservedObject var viewModel: LobbyViewModel

    var body: some View {
        ClubAccessCard(sessionToken: viewModel.onlineAccountSessionToken, signInModel: viewModel)
    }
}

struct ClubAccessCard: View {
    @Environment(\.tableTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var club: ClubMembership
    let sessionToken: String?
    var signInModel: LobbyViewModel?
    var showsTableRequirement = false

    init(sessionToken: String?, signInModel: LobbyViewModel? = nil, showsTableRequirement: Bool = false,
         membership: ClubMembership = .shared) {
        self.sessionToken = sessionToken
        self.signInModel = signInModel
        self.showsTableRequirement = showsTableRequirement
        self.club = membership
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                hero
                if AppIdentifiers.usesClubSandbox {
                    Label(ClubCopy.sandboxNotice, systemImage: "testtube.2")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(theme.accentStrong)
                        .accessibilityIdentifier("club.sandbox")
                }
                if showsTableRequirement {
                    Label(ClubCopy.text(.tableNeedsAccess), systemImage: "info.circle")
                        .font(.subheadline)
                        .foregroundStyle(theme.accentStrong)
                }
                benefits
                if let status = club.status, status.enabled, status.quotaEnforced != false,
                   status.requiresAppleSignIn == false, let remaining = status.freeRemaining, let limit = status.freeLimit {
                    LabeledContent(ClubCopy.text(.remaining), value: "\(remaining) / \(limit)")
                        .font(.subheadline)
                        .accessibilityIdentifier("club.remaining")
                }
                offerDetails
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let product = purchasableProduct {
                purchaseFooter(product)
            }
        }
        .foregroundStyle(theme.textPrimary)
        .tint(theme.accentStrong)
        .feltBackground()
        .navigationTitle(ClubCopy.text(.title))
        .themeNavigationChrome()
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("club.access")
        .task(id: sessionToken) { await club.connect(sessionToken: sessionToken) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, !club.isBusy { Task { await club.connect(sessionToken: sessionToken) } }
        }
    }

    private var purchasableProduct: Product? {
        guard sessionToken != nil, club.status?.enabled == true, club.status?.isSubscribed != true,
              club.status?.requiresAppleSignIn == false, club.status?.purchasesAvailable == true,
              club.status?.appAccountToken != nil else { return nil }
        return club.product
    }

    private var hero: some View {
        VStack(spacing: 10) {
            ClubIllustration()
            Text(ClubCopy.text(.title).uppercased())
                .font(.caption.weight(.bold))
                .tracking(3)
                .foregroundStyle(theme.accentStrong)
                .accessibilityHidden(true)
            Text(ClubCopy.text(.headline))
                .font(.system(.largeTitle, design: .serif).weight(.semibold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("club.headline")
        }
        .frame(maxWidth: .infinity)
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 14) {
            benefit("infinity", .unlimited, .unlimitedDetail)
            benefit("person.3.fill", .oneTable, .oneTableDetail)
            benefit("suit.spade.fill", .fiveFree, .fiveFreeDetail)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.panel, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18).strokeBorder(theme.accent.opacity(0.24), lineWidth: 1)
        }
    }

    private func benefit(_ icon: String, _ title: ClubCopy.Key, _ detail: ClubCopy.Key) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.accentStrong)
                .frame(width: 34, height: 34)
                .background(theme.accent.opacity(0.14), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(ClubCopy.text(title)).font(.subheadline.weight(.semibold))
                Text(ClubCopy.text(detail)).font(.footnote).foregroundStyle(theme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var offerDetails: some View {
        VStack(alignment: .leading, spacing: 12) {
            checkoutStatus
            if let error = club.errorText, sessionToken != nil {
                Text(verbatim: error).foregroundStyle(theme.error)
            }
            if let notice = club.notice, sessionToken != nil { Text(verbatim: notice) }
            if sessionToken != nil, AppIdentifiers.clubStoreEnvironment != nil, club.status?.enabled == true,
               club.status?.requiresAppleSignIn == false, club.status?.purchasesAvailable == true {
                Button(ClubCopy.text(.restore)) { Task { await club.restore() } }
                    .disabled(club.isBusy || club.isLoading)
                    .accessibilityIdentifier("club.restore")
                Text(ClubCopy.text(.renewal)).font(.caption)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { legalLinks }
                VStack(alignment: .leading, spacing: 8) { legalLinks }
            }
            if club.status?.isSubscribed == true {
                Text(ClubCopy.text(.legal)).font(.caption)
            }
        }
        .font(.footnote)
        .foregroundStyle(theme.textSecondary)
    }

    @ViewBuilder
    private var checkoutStatus: some View {
        if club.isLoading && club.product == nil && sessionToken != nil {
            ProgressView(ClubCopy.text(.loading))
        } else if club.status?.isSubscribed == true, sessionToken != nil {
            Label(ClubCopy.text(.subscribed), systemImage: "checkmark.seal.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.accentStrong)
        } else if sessionToken == nil || club.status?.requiresAppleSignIn == true {
            if let signInModel {
                Text(ClubCopy.text(.signInHere))
                if signInModel.isOnlineRoomLoading {
                    ProgressView()
                } else {
                    OnlineAppleSignInButton(viewModel: signInModel)
                }
                if let error = signInModel.errorText {
                    Text(verbatim: error).foregroundStyle(theme.error)
                }
            } else {
                Text(ClubCopy.text(.signIn))
            }
        } else if club.status?.enabled == false {
            Text(ClubCopy.text(.notLaunched))
                .accessibilityIdentifier("club.unavailable")
        } else if purchasableProduct == nil {
            Text(ClubCopy.text(club.status?.enabled == true ? .checkoutUnavailable : .accessCheckFailed))
                .accessibilityIdentifier("club.unavailable")
            Button(ClubCopy.text(.refresh)) { Task { await club.connect(sessionToken: sessionToken) } }
                .disabled(club.isLoading || club.isBusy)
        }
    }

    @ViewBuilder
    private var legalLinks: some View {
        Link(ClubCopy.text(.terms), destination: URL(string: "https://guruofcards.com/apps/preferans/terms/")!)
        Link(ClubCopy.text(.privacy), destination: URL(string: "https://guruofcards.com/apps/preferans/privacy/")!)
        if !AppIdentifiers.usesClubSandbox {
            Link(ClubCopy.text(.manage), destination: URL(string: "https://apps.apple.com/account/subscriptions")!)
        }
    }

    private func purchaseFooter(_ product: Product) -> some View {
        VStack(spacing: 5) {
            Button {
                Task { await club.purchase() }
            } label: {
                if club.isBusy {
                    ProgressView().tint(theme.onAccent)
                        .frame(maxWidth: .infinity)
                } else {
                    Text("\(ClubCopy.text(.subscribe)) · \(product.displayPrice) / \(ClubCopy.text(.monthly))")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.feltPrimary)
            .disabled(club.isBusy || club.isLoading)
            .accessibilityIdentifier("club.subscribe")
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 10)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .background(theme.panel.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Divider() }
    }
}

private struct ClubIllustration: View {
    private let brass = ThemeSwatch(0xEBCD85).color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20)
                .fill(
                    RadialGradient(
                        colors: [ThemeSwatch(0x386754).color, ThemeSwatch(0x12251E).color],
                        center: .init(x: 0.5, y: 0.34), startRadius: 15, endRadius: 218
                    )
                )
            ForEach(0..<3) { ring in
                Ellipse()
                    .strokeBorder(brass.opacity(0.12 + Double(ring) * 0.04), lineWidth: 1)
                    .frame(width: CGFloat(148 + ring * 37), height: CGFloat(69 + ring * 24))
            }
            card("A", suit: "suit.spade.fill", ink: ThemeSwatch(0x19231F).color)
                .rotationEffect(.degrees(-19))
                .offset(x: -38, y: 0)
            card("K", suit: "suit.heart.fill", ink: ThemeSwatch(0x9E3F37).color)
                .rotationEffect(.degrees(18))
                .offset(x: 38, y: 0)
            Circle()
                .fill(LinearGradient(colors: [brass, ThemeSwatch(0xA97A30).color],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 49, height: 49)
                .overlay {
                    Circle().strokeBorder(ThemeSwatch(0x634A2A).color.opacity(0.65), lineWidth: 1).padding(4)
                    Image(systemName: "suit.club.fill").font(.title3.weight(.bold))
                        .foregroundStyle(ThemeSwatch(0x20271D).color)
                }
                .shadow(color: .black.opacity(0.35), radius: 5, y: 3)
                .offset(y: 27)
        }
        .frame(height: 148)
        .overlay {
            RoundedRectangle(cornerRadius: 20).strokeBorder(brass.opacity(0.32), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }

    private func card(_ rank: String, suit: String, ink: Color) -> some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(ThemeSwatch(0xF5E9CA).color)
            .frame(width: 58, height: 86)
            .overlay {
                RoundedRectangle(cornerRadius: 6).strokeBorder(ink.opacity(0.23), lineWidth: 1).padding(4)
                Image(systemName: suit).font(.system(size: 24))
            }
            .overlay(alignment: .topLeading) {
                Text(rank).font(.system(size: 13, weight: .semibold, design: .serif)).padding(8)
            }
            .foregroundStyle(ink)
            .shadow(color: .black.opacity(0.32), radius: 5, y: 4)
    }
}

#if DEBUG
struct ClubReviewPreview: View {
    @StateObject private var membership: ClubMembership

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ClubReviewStatusProtocol.self]
        let api = ClubAPI(baseURL: URL(string: "https://club-review.invalid")!,
                          session: URLSession(configuration: config))
        _membership = StateObject(wrappedValue: ClubMembership(api: api))
    }

    var body: some View {
        NavigationStack {
            ClubAccessCard(sessionToken: "review-preview", membership: membership)
        }
    }
}

private final class ClubReviewStatusProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, url.host == "club-review.invalid",
              url.path == "/v2/club", request.httpMethod == "GET" else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let data = Data(#"{"enabled":true,"purchasesAvailable":true,"isSubscribed":false,"requiresAppleSignIn":false,"appAccountToken":"00000000-0000-5000-A000-000000000001","freeRemaining":5,"freeLimit":5}"#.utf8)
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
#endif
