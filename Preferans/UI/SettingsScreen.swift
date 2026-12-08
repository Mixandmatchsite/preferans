import SwiftUI
import CardGameUI
import PreferansEngine
#if canImport(UIKit)
import UIKit
#endif

/// Single home for admin/user preferences. Game-config items (seat count,
/// roster, bot speed) live in the lobby because they're per-table; this
/// screen only collects things that persist across launches.
public struct SettingsScreen: View {
    @Environment(\.tableTheme) private var theme
    @ObservedObject private var analytics = AppAnalytics.shared
    @AppStorage(SettingsKeys.revealAllHands) private var revealAllHands = false
    @AppStorage(SettingsKeys.cardSuitDisplayOrder) private var cardSuitDisplayOrderRaw: String = CardSuitDisplayOrder.default.rawValue

    private let onDeleteOnlineAccount: (@MainActor () async throws -> Void)?
    private let clubLobby: LobbyViewModel?

    public init(
        onDeleteOnlineAccount: (@MainActor () async throws -> Void)? = nil
    ) {
        self.onDeleteOnlineAccount = onDeleteOnlineAccount
        clubLobby = nil
    }

    init(viewModel: LobbyViewModel, onDeleteOnlineAccount: @escaping @MainActor () async throws -> Void) {
        self.onDeleteOnlineAccount = onDeleteOnlineAccount
        clubLobby = viewModel
    }

    public var body: some View {
        CardGameSettingsForm(
            title: Text("Settings"),
            doneTitle: Text("Done"),
            ids: SettingsFormIDs(screen: UIIdentifiers.screenSettings, done: UIIdentifiers.buttonDismissSheet)
        ) {
            clubSection
        } appearance: {
            FeltFormSection(header: Text("Appearance")) {
                ThemeSettingsRow(title: Text("Table theme"), accessibilityID: UIIdentifiers.settingsThemePicker) {
                    ThemeGallery()
                }
            }
        } game: {
            tableSection
        } language: {
            LanguageSettingsSection(
                store: AppLanguage.store,
                strings: LanguageStrings(title: Text("Language")),
                section: LanguageSectionStrings(
                    header: Text("Language"),
                    footer: Text("Applies after restarting the app."),
                    restartTitle: Text("Restart required"),
                    restartMessage: Text("Language will switch on next launch."),
                    restartDismiss: Text("Done")
                ),
                accessibilityID: UIIdentifiers.settingsLanguagePicker
            )
        } account: {
            accountSection
        } legal: {
            FeltFormSection(header: Text("Usage analytics"), footer: Text("analytics.settings.explanation")) {
                Toggle("Share usage analytics", isOn: Binding(
                    get: { analytics.choice == .allowed }, set: { analytics.setAllowed($0) }
                )).accessibilityIdentifier("settings.analytics")
                Text(analytics.isOperational ? "analytics.status.active" : "analytics.status.off")
                    .accessibilityIdentifier("settings.analyticsStatus")
            }
            FeltFormSection(header: Text("Privacy")) {
                LegalLinksView([
                    LegalLink(title: Text("Privacy Policy"), url: URL(string: "https://guruofcards.com/apps/preferans/privacy/")!),
                    LegalLink(title: Text("Terms of Use"), url: URL(string: "https://guruofcards.com/apps/preferans/terms/")!)
                ], arrangement: .rows)
            }
        } debug: {
            #if DEBUG
            FeltFormSection(
                header: Text("Admin"),
                footer: Text("Renders every seat's cards face-up. For hot-seat review and screenshot recipes — leave off for normal play.")
            ) {
                Toggle("Reveal all hands", isOn: $revealAllHands)
            }
            #endif
        } about: {
            FeltFormSection(header: Text("About")) {
                AboutVersionRow(title: Text("Version"))
            }
        }
    }

    private var clubSection: some View {
        FeltFormSection {
            NavigationLink {
                if let clubLobby {
                    ClubOfferScreen(viewModel: clubLobby)
                } else {
                    ClubAccessCard(sessionToken: OnlineAccountSessionStore.token())
                }
            } label: {
                Label(ClubCopy.text(.join), systemImage: "suit.club.fill")
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.accentStrong)
            }
            .accessibilityIdentifier("settings.club")
        }
    }

    private var accountSection: some View {
        AccountDeletionSection(
            strings: AccountDeletionStrings(
                header: Text("Account"),
                statusTitle: Text("Online account"),
                deleteTitle: Text("Delete online account"),
                deletingTitle: Text("Deleting online account…"),
                explanation: Text("Permanently deletes the server account, revokes its sessions and room credentials, and clears local account data. Shared game results retain only an anonymized seat."),
                unavailableExplanation: Text("Return to the lobby before deleting the online account."),
                explanationTitle: Text("What account deletion removes"),
                confirmTitle: Text("settings.account.delete.confirmation.title"),
                confirmMessage: Text("This permanently deletes the server account and game library, removes your identity from rooms, and clears this device. Active games you joined will be abandoned. You can register again later."),
                confirmAction: Text("Delete online account"),
                cancel: Text("Cancel"),
                failureTitle: Text("Account deletion failed"),
                failureDismiss: Text("OK")
            ),
            status: { Text(verbatim: Self.accountStatusText()) },
            onDelete: onDeleteOnlineAccount.map { deletion in
                { @MainActor in
                    try await deletion()
                    analytics.setAllowed(false)
                }
            },
            accessibilityID: UIIdentifiers.onlineDeleteAccount
        )
    }

    private var tableSection: some View {
        FeltFormSection(
            header: Text("Table"),
            footer: Text("Controls the visual order of face-up cards in hands.")
        ) {
            Picker("Suit order", selection: $cardSuitDisplayOrderRaw) {
                ForEach(CardSuitDisplayOrder.allCases) { order in
                    Text(order.displayName).tag(order.rawValue)
                }
            }
        }
    }

    private static func accountStatusText() -> String {
        if let data = UserDefaults.standard.data(forKey: SettingsKeys.onlineRegisteredAccount),
           let account = try? PreferansJSONCoder.decoder.decode(RegisteredOnlineAccount.self, from: data),
           account.schemaVersion == AppIdentifiers.onlineAccountSchemaVersion,
           OnlineAccountSessionStore.token() != nil {
            return account.provider == .apple
                ? String(localized: "Signed in with Apple")
                : String(localized: "Guest account registered")
        }
        if let name = UserDefaults.standard.string(forKey: SettingsKeys.onlineDisplayName),
           !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return String(localized: "Display name saved")
        }
        return String(localized: "No saved account")
    }

}
