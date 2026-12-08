import SwiftUI
import CardGameUI
import PreferansEngine
import StoreKit
#if canImport(UIKit)
import UIKit
#endif

@main
struct PreferansApp: App {
    #if canImport(GameKit) && canImport(UIKit)
    @StateObject private var gameCenter = GameCenterService()
    #endif

    private let animationsDisabled: Bool
    @State private var storeReady = !AppIdentifiers.requiresStoreResolution
    @State private var pendingInvite: URL?

    init() {
        // Default to Ukrainian on first launch (overridable in Settings). Has
        // to land before any view loads so `Bundle.main`'s catalog lookup
        // picks the right language for this process. Explicit UI-test flags
        // pin a catalog without depending on simulator or persisted state.
        let args = ProcessInfo.processInfo.arguments
        #if DEBUG
        if let index = args.firstIndex(of: UITestFlags.theme), index + 1 < args.count {
            UserDefaults.standard.set(AppTheme.resolve(args[index + 1]).rawValue, forKey: SettingsKeys.appTheme)
        }
        if args.contains("-preferansClubSandbox"), args.contains("-preferansClubSandboxDiagnostics") {
            Task { await ClubMembership.reportSandboxStoreKit() }
        }
        #endif
        if let pinnedLanguage = TestHarness.pinnedLanguage(in: args) {
            AppLanguage.apply(pinnedLanguage)
        } else {
            AppLanguage.apply(AppLanguage.current)
        }
        AppAnalytics.shared.startIfAllowed()

        // UIKit's flag stops UIView animations; the SwiftUI .transaction
        // modifier below stops implicit/explicit SwiftUI animations the
        // UIKit flag misses. Both are needed to land XCUITest taps on
        // settled frames instead of mid-transition.
        let disabled = TestHarness.disableAnimations(in: ProcessInfo.processInfo.arguments)
        self.animationsDisabled = disabled
        #if canImport(UIKit)
        if disabled {
            UIView.setAnimationsEnabled(false)
        }
        #endif
    }

    @ViewBuilder
    private var rootContent: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains(UITestFlags.previewSettlement) {
            SettlementPreviewGallery()
        } else if ProcessInfo.processInfo.arguments.contains("-uiTestClubReview") {
            ClubReviewPreview()
        } else {
            RootLaunchView(pendingInvite: $pendingInvite)
        }
        #else
        if storeReady {
            RootLaunchView(pendingInvite: $pendingInvite)
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).feltBackground()
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            rootContent
                .appAppearance()
                .onOpenURL { pendingInvite = $0 }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    if let url = activity.webpageURL { pendingInvite = url }
                }
                .task {
                    guard !storeReady else { return }
                    let result = try? await AppTransaction.shared
                    let environment: ClubStoreEnvironment?
                    if case let .verified(transaction) = result,
                       transaction.bundleID == Bundle.main.bundleIdentifier {
                        environment = ClubStoreEnvironment(transaction.environment)
                    } else {
                        environment = nil
                    }
                    finishStoreResolution(environment)
                }
                .task {
                    guard !storeReady else { return }
                    // A missing App Store receipt must not prevent offline play.
                    try? await Task.sleep(for: .seconds(4))
                    finishStoreResolution(nil)
                }
                .environment(\.locale, Locale(identifier: AppLanguage.current.rawValue))
                .transaction { transaction in
                    if animationsDisabled { transaction.animation = nil }
                }
                #if canImport(GameKit) && canImport(UIKit)
                .environmentObject(gameCenter)
                // Game Center authentication is intentionally deferred to
                // an explicit user tap on the lobby's "Sign in to Game
                // Center" button. Auto-authenticating at launch would
                // probe Game Center on every cold start and surface a
                // "local player not authenticated" error before the user
                // had any chance to opt in.
                #endif
        }
    }

    private func finishStoreResolution(_ environment: ClubStoreEnvironment?) {
        guard !storeReady, !Task.isCancelled else { return }
        AppIdentifiers.resolveStoreEnvironment(environment)
        storeReady = true
    }
}
