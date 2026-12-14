import Foundation
import CardGameUI
import PreferansEngine
import os

public enum AppIdentifiers {
    private struct StoreResolution {
        var isResolved = false
        var environment: ClubStoreEnvironment?
    }

    private static let storeResolution = OSAllocatedUnfairLock(initialState: StoreResolution())

    /// Add this ID in a .gamekit bundle / App Store Connect if you use Game Center Activities.
    public static let gameCenterActivityID = "com.mixandmatch.preferans.activity.table"

    #if PREFERANS_CLUB_TESTFLIGHT
    public static let roomWorkerBaseURL = clubSandboxEndpoint
    public static let inviteBaseURL = clubSandboxEndpoint
    #else
    public static var roomWorkerBaseURL: URL {
        localTestRoomWorkerURL ?? clubSandboxWorkerURL
            ?? URL(string: "https://preferans-room-worker.dmytro-gusev.workers.dev")!
    }
    public static var inviteBaseURL: URL {
        localTestRoomWorkerURL ?? clubSandboxWorkerURL
            ?? URL(string: "https://guruofcards.com/apps/preferans")!
    }
    #endif

    private static let clubSandboxEndpoint = URL(string: "https://preferans-club-sandbox.dmytro-gusev.workers.dev")!

    private static var localTestRoomWorkerURL: URL? {
        #if DEBUG && !PREFERANS_CLUB_TESTFLIGHT
        TestHarness.localRoomWorkerURL()
        #else
        nil
        #endif
    }

    static var requiresStoreResolution: Bool {
        #if DEBUG || PREFERANS_CLUB_TESTFLIGHT
        false
        #else
        !storeResolution.withLock { $0.isResolved }
        #endif
    }

    // Choose once before instantiating the lobby and its account stores.
    static func resolveStoreEnvironment(_ environment: ClubStoreEnvironment?) {
        storeResolution.withLock {
            guard !$0.isResolved else { return }
            $0 = StoreResolution(isResolved: true, environment: environment)
        }
    }

    static var clubStoreEnvironment: ClubStoreEnvironment? {
        #if PREFERANS_CLUB_TESTFLIGHT
        .sandbox
        #elseif DEBUG
        localTestRoomWorkerURL == nil && ProcessInfo.processInfo.arguments.contains("-preferansClubSandbox")
            ? .sandbox : .production
        #else
        storeResolution.withLock { $0.environment }
        #endif
    }

    static var usesClubSandbox: Bool { clubStoreEnvironment == .sandbox }

    private static var clubSandboxWorkerURL: URL? {
        usesClubSandbox ? clubSandboxEndpoint : nil
    }

    /// A test worker must never receive a production identity or replace its
    /// saved credentials. Relaunches retain the isolated QA identity so the
    /// native resume and account-deletion paths can be exercised.
    static var onlineStorageSuffix: String {
        if usesClubSandbox { return ".club-sandbox-v1" }
        // Never send the old server's bearer/seat credentials to the new backend.
        // Preserve legacy storage so this update does not erase old account data.
        guard let url = localTestRoomWorkerURL else { return ".owner-v1" }
        return ".uiTestLocal.\(url.host ?? "localhost").\(url.port ?? 80)"
    }

    /// Clean-break worker account protocol. V1 identities are intentionally
    /// rejected so every online player registers through the authenticated API.
    public static let onlineAccountSchemaVersion = 2
    public static let gameWireSchemaVersion = PreferansWireSchema.current
}

/// UserDefaults keys for settings persisted across launches. Centralised
/// so a typo can't silently bind a toggle to a key nothing reads.
public enum SettingsKeys {
    public static let iPadScoreSidebar = "settings.iPadScoreSidebar"

    /// App-wide appearance, applied immediately without changing game state.
    public static let appTheme = "settings.appTheme"
    public static let cardFace = "settings.cardFace"
    public static let cardBack = "settings.cardBack"

    /// Admin/debug toggle — when on, every seat's hand is rendered face-up
    /// in the projection (handy for hot-seat review or screenshot recipes,
    /// not appropriate for online play).
    public static let revealAllHands = "settings.revealAllHands"

    /// Preferred UI language code (BCP-47). When set, written into
    /// `AppleLanguages` at app start so Foundation/SwiftUI pick the matching
    /// strings catalog. Defaults to `uk` per product requirement.
    public static let appLanguage = "settings.appLanguage"

    /// Preferred visual suit order for face-up hands on the card table.
    /// This is intentionally presentation-only; engine card comparison
    /// remains tied to game/bid order.
    public static let cardSuitDisplayOrder = "settings.cardSuitDisplayOrder"

    /// Persisted Sign in with Apple identity used for worker-backed rooms.
    public static let onlineRegisteredAccount = "settings.onlineRegisteredAccount" + AppIdentifiers.onlineStorageSuffix

    /// Legacy v1 key retained only so Settings can erase old local identity
    /// debris. V2 guest IDs are server-issued and live in RegisteredOnlineAccount.
    public static let onlineAnonymousAccountID = "settings.onlineAnonymousAccountID" + AppIdentifiers.onlineStorageSuffix

    /// Display name the player chose for online rooms when not signed in.
    /// Kept separate from the local bot roster so the two never bleed together.
    public static let onlineDisplayName = "settings.onlineDisplayName" + AppIdentifiers.onlineStorageSuffix

    /// House-rule variant selected for both bot and online rooms.
    public static let onlineVariant = "settings.onlineVariant"

    /// First-run product tour completion flag.
    public static let firstLaunchOnboardingCompleted = "settings.firstLaunchOnboardingCompleted"

    /// Per-player pulka preset selected for newly-created local and online tables.
    public static let pulkaLimit = "settings.pulkaLimit"

    /// Custom per-player pulka value used when the custom preset is selected.
    public static let customPulkaPerPlayer = "settings.customPulkaPerPlayer"

    /// Custom shared table total for Leningrad/Wien. Kept separate from the
    /// Sochi per-player value so switching conventions never changes meaning.
    public static let customPulkaTableTotal = "settings.customPulkaTableTotal"

    /// Negotiated raspasy price and auction-exit progressions. These are
    /// match settings rather than properties of the named scoring convention.
    public static let raspasyPenaltyProgression = "settings.raspasyPenaltyProgression"
    public static let raspasyExitProgression = "settings.raspasyExitProgression"
}

/// Catalog-localized languages the user can pick from in Settings. The
/// raw value is the BCP-47 code that lands in `AppleLanguages`. Storage and
/// resolution go through the shared `AppLanguageStore`.
public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case uk
    case ru
    case en

    public var id: String { rawValue }

    public static let `default`: AppLanguage = .uk

    /// `settings.appLanguage`, no "follow the device" choice, Ukrainian by
    /// default, mirrored into `AppleLanguages` so the catalog switches on the
    /// next launch. Endonyms come from the portfolio list.
    public static let store = AppLanguageStore(
        options: AppLanguageOption.subset(allCases.map(\.rawValue)),
        storageKey: SettingsKeys.appLanguage,
        systemValue: nil,
        defaultValue: AppLanguage.default.rawValue,
        writesAppleLanguages: true
    )

    /// Resolve the persisted choice (or default) for the current process.
    public static var current: AppLanguage {
        store.currentChoice().option.flatMap { AppLanguage(rawValue: $0.code) } ?? .default
    }

    /// Apply `lang` to `AppleLanguages` so the next bundle lookup picks
    /// the matching catalog. Call this before any view loads (i.e. in
    /// `App.init`). Persistence lives in the `appLanguage` key.
    public static func apply(_ lang: AppLanguage) {
        store.select(lang.rawValue)
    }
}


/// JSON encoder/decoder factories for every persistence and wire path
/// (worker snapshots and GameKit messages). Both use ISO-8601 dates so a record
/// written by one can be read by the other. Returning a fresh coder for each
/// access prevents mutable Foundation coder configuration from leaking across
/// callers or crossing concurrency domains as shared state.
public enum PreferansJSONCoder {
    public static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    public static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
