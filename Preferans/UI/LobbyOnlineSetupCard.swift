import SwiftUI
import CardGameUI
import PreferansEngine
#if canImport(AuthenticationServices)
import AuthenticationServices
import CryptoKit
#endif

// MARK: - Online setup card

extension LobbyView {
    var onlineSetupCard: some View {
        VStack(spacing: 12) {
            if viewModel.onlineAccountSessionToken == nil {
                onlineIdentitySection
            } else {
                HStack {
                    onlineTab(.findTable, title: "Find a table", icon: "magnifyingglass")
                    onlineTab(.createTable, title: "Create a table", icon: "plus")
                    Menu {
                        Button("Sign out", role: .destructive) {
                            viewModel.clearRegisteredOnlineAccount()
                        }
                    } label: {
                        Image(systemName: "person.crop.circle")
                            .font(.title3)
                            .frame(minWidth: 44, minHeight: 44)
                            .foregroundStyle(theme.accentStrong)
                    }
                    .accessibilityLabel(Text("Signed in as \(viewModel.currentOnlineDisplayName)"))
                }
                .disabled(viewModel.isOnlineRoomLoading)
                switch viewModel.onlineIntent {
                case .findTable:
                    LobbyPublicTablesSection(viewModel: viewModel, lobby: publicLobby)
                    onlineJoinSection
                case .createTable:
                    onlineCreateSection
                }
            }
        }
        .onChange(of: viewModel.onlineTableVisibility) { _, visibility in
            if visibility == .publicTable {
                viewModel.onlineComposition = OnlineSeatSlot.defaultComposition(count: viewModel.onlineComposition.count)
                if !PreferansVariant.publicCases.contains(viewModel.onlineVariant) { viewModel.onlineVariant = .odesa }
            }
        }
    }

    private func onlineTab(_ intent: OnlineLobbyIntent, title: LocalizedStringKey, icon: String) -> some View {
        let selected = intent == viewModel.onlineIntent
        return Button {
            guard !selected else { return }
            if intent == .findTable { viewModel.prepareOnlineTableSearch() }
            else { viewModel.prepareOnlineTableCreation() }
        } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(FeltButtonStyle(emphasis: selected ? .primary : .secondary))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier("online.\(intent.rawValue)")
    }

    private var onlineCreateSection: some View {
        Group {
            SectionPanel(Text("Who can join?"), systemImage: "person.2.fill") {
                Picker("Who can join?", selection: $viewModel.onlineTableVisibility) {
                    Text("Public table").tag(OnlineTableVisibility.publicTable)
                    Text("Invite only").tag(OnlineTableVisibility.privateTable)
                }
                .adaptivePickerStyle()
                Group {
                    if viewModel.onlineTableVisibility == .publicTable {
                        Text("Other players can find your table without an invitation.")
                    } else { Text("Only players with your room code or invite link can join.") }
                }
                .font(.caption).foregroundStyle(theme.textSecondary)
            }
            onlineCompositionSection
            onlineVariantSection
        }
    }

    /// Online seat composition — the host picks how many seats and, for each
    /// non-host seat, whether it's an open invite or a bot. Entirely separate
    /// from the local `seats` roster.
    private var onlineVariantSection: some View {
        SectionPanel(Text("Variant"), systemImage: "slider.horizontal.3") {
            variantControls
            pulkaLimitPicker
            if viewModel.onlineTableVisibility == .privateTable { raspasyControls }
        }
    }

    /// Shared convention controls for local and online play. A convention is a
    /// rules choice, not a networking choice, so both lobby paths must seed the
    /// same engine profile and pool-closing policy.
    var variantControls: some View {
        Group {
            if !layoutPolicy.usesTabletChrome && !layoutPolicy.usesAccessibilityText {
                compactVariantGrid
            } else {
                Picker("Variant", selection: $viewModel.onlineVariant) {
                    ForEach(availableVariants) { variant in
                        Text(variantTitle(variant)).tag(variant)
                    }
                }
                .adaptivePickerStyle()
                .accessibilityIdentifier(UIIdentifiers.onlineVariantPicker)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(viewModel.onlineVariant.standardName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.textPrimary)
                Text(viewModel.onlineVariant.summary)
                    .font(.caption)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.shade.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    /// Four long convention names do not fit four equal segments on an
    /// iPhone. Two full-width rows preserve direct selection and keep every
    /// visible label readable; iPad retains the denser segmented control.
    private var compactVariantGrid: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
            spacing: 8
        ) {
            ForEach(availableVariants) { variant in
                let selected = viewModel.onlineVariant == variant
                Button {
                    viewModel.onlineVariant = variant
                } label: {
                    Text(variantTitle(variant))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .foregroundStyle(selected ? theme.onAccent : theme.textPrimary)
                        .background(
                            selected ? theme.accentStrong : theme.shade.opacity(0.22),
                            in: RoundedRectangle(cornerRadius: 9)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("\(UIIdentifiers.onlineVariantPicker).\(variant.rawValue)")
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(UIIdentifiers.onlineVariantPicker)
    }

    private var availableVariants: [PreferansVariant] {
        viewModel.lobbyMode == .online && viewModel.onlineTableVisibility == .publicTable
            ? PreferansVariant.publicCases : PreferansVariant.allCases
    }

    private func variantTitle(_ variant: PreferansVariant) -> LocalizedStringKey {
        viewModel.lobbyMode == .online && variant == .kruty ? "Home rules: Kruty" : variant.title
    }

    private var onlineCompositionSection: some View {
        SectionPanel(Text("Seats"), systemImage: "person.3.fill") {
            onlineTableSizeRow
            if viewModel.onlineTableVisibility == .privateTable {
                VStack(spacing: 6) {
                    ForEach(Array(viewModel.onlineComposition.enumerated()), id: \.element.id) { index, slot in
                        onlineSeatRow(index: index, slot: slot)
                    }
                }
            }
        }
    }

    private var onlineTableSizeRow: some View {
        HStack {
            Label {
                Text("Players")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.textPrimary)
            } icon: {
                Image(systemName: "person.3.fill")
                    .foregroundStyle(theme.accentStrong)
            }
            Spacer()
            Picker("Players", selection: onlineTableSizeBinding) {
                Text("3").tag(3)
                Text("4").tag(4)
            }
            .pickerStyle(.segmented)
            .frame(width: 96)
            .accessibilityIdentifier(UIIdentifiers.onlineTableSizePicker)
        }
        .padding(10)
        .background(theme.shade.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
    }

    private func onlineSeatRow(index: Int, slot: OnlineSeatSlot) -> some View {
        HStack(spacing: 10) {
            Image(systemName: seatIcon(for: slot.kind))
                .foregroundStyle(slot.kind == .you ? theme.accentStrong : theme.accent)
                .font(.title3)
                .frame(width: 24)
            if slot.kind == .you {
                Text(verbatim: viewModel.currentOnlineDisplayName.isEmpty ? String(localized: "You") : viewModel.currentOnlineDisplayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("badge.you")
                    .font(.caption2.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(theme.onAccent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(theme.accentStrong, in: Capsule())
            } else {
                Text("Seat \(index + 1)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if viewModel.onlineTableVisibility == .publicTable {
                    Text("Open seat").font(.caption).foregroundStyle(theme.accentStrong)
                } else {
                Picker("Seat \(index + 1)", selection: onlineSeatKindBinding(index)) {
                    Text("Friend").tag(OnlineSeatSlot.Kind.invite)
                    Text("Bot").tag(OnlineSeatSlot.Kind.bot)
                }
                .pickerStyle(.segmented)
                .frame(width: 130)
                .accessibilityIdentifier(UIIdentifiers.onlineSeatKindPicker(index: index))
                }
            }
        }
        .padding(10)
        .background(theme.shade.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(UIIdentifiers.onlineSeatRow(index: index))
    }

    private func seatIcon(for kind: OnlineSeatSlot.Kind) -> String {
        switch kind {
        case .you:    return "person.crop.circle.fill"
        case .invite: return "person.badge.plus"
        case .bot:    return "cpu"
        }
    }

    private var onlineTableSizeBinding: Binding<Int> {
        Binding(
            get: { viewModel.onlineComposition.count },
            set: { viewModel.setOnlineTableSize($0) }
        )
    }

    private func onlineSeatKindBinding(_ index: Int) -> Binding<OnlineSeatSlot.Kind> {
        Binding(
            get: {
                viewModel.onlineComposition.indices.contains(index)
                    ? viewModel.onlineComposition[index].kind
                    : .invite
            },
            set: { viewModel.setOnlineSeatKind($0, at: index) }
        )
    }

    /// Prominent, in-context affordance shown the moment a valid invite code is
    /// present (pasted or arrived via a `/join/<code>` link) — replacing the old
    /// behavior where the code silently dropped into the text field with no cue.
    private func readyToJoinRow(code: String) -> some View {
        Button {
            viewModel.joinCloudflareOnlineRoom()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "ticket.fill")
                    .foregroundStyle(theme.accentStrong)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Join table \(code)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.textPrimary)
                    Text("Tap to take a seat")
                        .font(.caption2)
                        .foregroundStyle(theme.textMuted)
                }
                Spacer(minLength: 0)
                if viewModel.isOnlineRoomLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.title3)
                        .foregroundStyle(theme.accentStrong)
                }
            }
            .padding(12)
            .background(theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(theme.accent.opacity(0.40), lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isOnlineRoomLoading || viewModel.onlineIdentityValidationError != nil)
        .accessibilityIdentifier(UIIdentifiers.onlineJoinRoom)
    }

    @ViewBuilder
    private var onlineIdentitySection: some View {
        SectionPanel(Text("Play online"), systemImage: "person.crop.circle.fill") {
            if viewModel.isOnlineRoomLoading {
                ProgressView("Signing in…")
                    .tint(theme.accentStrong)
            } else {
                OnlineAppleSignInButton(viewModel: viewModel)

                onlineNameField

                Button {
                    viewModel.registerGuestOnlineAccount()
                } label: {
                    Label("Continue as Guest", systemImage: "person.crop.circle.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.accent)
                .disabled(
                    viewModel.isOnlineRoomLoading ||
                    viewModel.onlineDisplayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
                .accessibilityIdentifier(UIIdentifiers.onlineRegisterAsGuest)
            }
        }
    }

    /// Guest path: paste/read an invite, take a seat. The prominent
    /// ready-to-join row doubles as the single join trigger — the field on
    /// its own can't be "submitted invalid", so no second button is needed.
    private var onlineJoinSection: some View {
        SectionPanel(Text("Join a table"), systemImage: "ticket.fill") {
            if let pendingCode = viewModel.pendingJoinRoomCode {
                readyToJoinRow(code: pendingCode)
            }
            TextField(
                "Paste link or code",
                text: $viewModel.onlineJoinRoomCode,
                prompt: Text("Paste link or code")
                    .foregroundStyle(theme.textMuted)
            )
            .textFieldStyle(.plain)
            .autocorrectionDisabled()
            #if canImport(UIKit)
            .textInputAutocapitalization(.characters)
            #endif
            .submitLabel(.go)
            .onSubmit {
                if viewModel.pendingJoinRoomCode != nil { viewModel.joinCloudflareOnlineRoom() }
            }
            .foregroundStyle(theme.textPrimary)
            .padding(10)
            .background(theme.shade.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityIdentifier(UIIdentifiers.onlineJoinRoomCode)
        }
    }

    var showsOnlineCreateBar: Bool {
        viewModel.lobbyMode == .online && viewModel.onlineIntent == .createTable
            && viewModel.onlineAccountSessionToken != nil
    }

    var onlineCreateBar: some View {
        VStack(spacing: 8) {
            if let error = viewModel.errorText {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(theme.error)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier(UIIdentifiers.lobbyError)
            }
            Button {
                viewModel.startCloudflareOnlineRoom()
            } label: {
                HStack {
                    if viewModel.isOnlineRoomLoading {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "person.3.sequence.fill")
                    }
                    Group {
                        if viewModel.isOnlineRoomLoading { Text("Opening your table…") }
                        else if viewModel.onlineTableVisibility == .publicTable { Text("Open public table") }
                        else { Text("Create invite link") }
                    }.fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.feltPrimary)
            .controlSize(.large)
            .disabled(
                viewModel.onlineSetupValidationError != nil
                    || viewModel.isOnlineRoomLoading
            )
            .accessibilityIdentifier(UIIdentifiers.onlineCreateRoom)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .frame(maxWidth: 540)
        .frame(maxWidth: .infinity)
        .feltBand()
    }

    private var onlineNameField: some View {
        HStack(spacing: 10) {
            Image(systemName: "person.crop.circle.fill")
                .font(.title3)
                .foregroundStyle(theme.accentStrong)
            TextField(
                "Your name",
                text: onlineNameBinding,
                prompt: Text("Your name").foregroundStyle(theme.textMuted)
            )
            .textFieldStyle(.plain)
            .autocorrectionDisabled()
            .foregroundStyle(theme.textPrimary)
            .accessibilityIdentifier(UIIdentifiers.onlineDisplayNameField)
        }
        .padding(10)
        .background(theme.shade.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
    }

    private var onlineNameBinding: Binding<String> {
        Binding(
            get: { viewModel.onlineDisplayName },
            set: { viewModel.setOnlineDisplayName($0) }
        )
    }
}

struct OnlineAppleSignInButton: View {
    let viewModel: LobbyViewModel
    @State private var nonce: String?

    var body: some View {
        #if canImport(AuthenticationServices)
        SignInWithAppleButton(.signIn, onRequest: configure, onCompletion: complete)
            .signInWithAppleButtonStyle(.black)
            .frame(height: 44)
            .frame(maxWidth: .infinity)
            .clipShape(Capsule())
            .accessibilityIdentifier(UIIdentifiers.onlineRegisterWithApple)
        #endif
    }

    #if canImport(AuthenticationServices)
    private func configure(_ request: ASAuthorizationAppleIDRequest) {
        request.requestedScopes = [.fullName]
        let value = UUID().uuidString.lowercased()
        nonce = value
        request.nonce = SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func complete(_ result: Result<ASAuthorization, Error>) {
        defer { nonce = nil }
        switch result {
        case let .success(authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                viewModel.errorText = String(localized: "Apple sign-in did not return an app account.")
                return
            }
            guard let tokenData = credential.identityToken,
                  let identityToken = String(data: tokenData, encoding: .utf8), let nonce else {
                viewModel.errorText = String(localized: "Apple sign-in did not return a verifiable identity.")
                return
            }
            viewModel.completeAppleRegistration(identityToken: identityToken, nonce: nonce, fullName: credential.fullName)
        case let .failure(error):
            if (error as? ASAuthorizationError)?.code != .canceled {
                viewModel.errorText = error.localizedDescription
            }
        }
    }
    #endif
}
