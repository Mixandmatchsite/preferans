import SwiftUI
import CardGameUI
import PreferansEngine

/// Normal iPad waiting rooms split invite and roster and center them on the
/// felt. Accessibility text and compact phone layouts keep their natural
/// top-aligned scroll so long labels and the keyboard never push the primary
/// controls out of view.
typealias OnlineWaitingRoomLayoutPolicy = TwoRegionLayoutPolicy

/// Pre-first-deal lobby for an online table. Replaces the old behavior of
/// dropping the host straight onto a bare felt with a "Deal" button: here the
/// host sees who's joined, shares the invite up front, and starts only once
/// every human seat is connected (or replaced by a bot). Guests see the same roster and a
/// "waiting for the host" caption. Once the host starts (sequence ≥ 1) the
/// parent swaps this for the live table.
public struct OnlineWaitingRoomView<Coordinator: OnlineGamePresenting>: View {
    @Environment(\.tableTheme) private var theme

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @ObservedObject public var coordinator: Coordinator
    public var roomCode: String
    public var inviteURL: URL?
    public var onLeaveTable: () -> Void

    @State private var showLeaveConfirm = false
    @State private var isStarting = false
    @State private var showClub = false
    @ObservedObject private var club = ClubMembership.shared

    public init(
        coordinator: Coordinator,
        roomCode: String,
        inviteURL: URL? = nil,
        onLeaveTable: @escaping () -> Void
    ) {
        self.coordinator = coordinator
        self.roomCode = roomCode
        self.inviteURL = inviteURL
        self.onLeaveTable = onLeaveTable
    }

    public var body: some View {
        GeometryReader { geometry in
            ScrollView {
                roomContent
                    .frame(
                        minHeight: layoutPolicy.centersContentVertically
                            ? max(0, geometry.size.height - 24)
                            : nil,
                        alignment: layoutPolicy.centersContentVertically ? .center : .top
                    )
            }
            .scrollIndicators(.hidden)
        }
        .feltBackground()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(UIIdentifiers.screenWaitingRoom)
        .onAppear { AppAnalytics.shared.track(.screen(.onlineWaiting)) }
        .alert(
            "Leave this table?",
            isPresented: $showLeaveConfirm
        ) {
            Button("Leave table", role: .destructive) {
                Task {
                    var canLeave = true
                    if coordinator.isPublicTable { canLeave = await coordinator.leaveWaitingTable() }
                    if canLeave { onLeaveTable() }
                }
            }
            Button("Stay", role: .cancel) {}
        } message: {
            if coordinator.isPublicTable { Text("Your seat will become available to another player.") }
            else { Text("You can return to this game from Your games in the lobby.") }
        }
        .onChange(of: coordinator.errorText) { _, newValue in
            // A failed start shouldn't leave the host stuck behind a disabled
            // button — re-enable the controls so they can retry.
            if newValue != nil { isStarting = false }
        }
        .onChange(of: coordinator.clubPassRequired) { _, required in
            if required { showClub = true }
        }
        .task {
            if coordinator.usesServerClub {
                await club.connect(sessionToken: OnlineAccountSessionStore.token())
            }
        }
        .sheet(isPresented: $showClub) {
            NavigationStack {
                ClubAccessCard(sessionToken: OnlineAccountSessionStore.token(),
                               showsTableRequirement: coordinator.clubPassRequired)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showClub = false }
                    }
                }
            }
        }
    }

    private var roomContent: some View {
        VStack(spacing: 18) {
            header
            adaptiveRoomLayout {
                inviteRegion
                    .frame(maxWidth: layoutPolicy.usesTwoRegionComposition ? 380 : .infinity)
                rosterRegion
                    .frame(maxWidth: layoutPolicy.usesTwoRegionComposition ? 620 : .infinity)
            }
        }
        .padding(.horizontal, layoutPolicy.isRegularWidth ? 36 : 18)
        .padding(.top, layoutPolicy.isRegularWidth ? 36 : 18)
        .padding(.bottom, 24)
        .frame(maxWidth: layoutPolicy.usesTwoRegionComposition ? 1_040 : (layoutPolicy.isRegularWidth ? 700 : 560))
        .frame(maxWidth: .infinity)
    }

    private var layoutPolicy: OnlineWaitingRoomLayoutPolicy {
        OnlineWaitingRoomLayoutPolicy(
            isRegularWidth: horizontalSizeClass == .regular,
            usesAccessibilityText: dynamicTypeSize.isAccessibilitySize
        )
    }

    private var adaptiveRoomLayout: AnyLayout {
        if layoutPolicy.usesTwoRegionComposition {
            AnyLayout(HStackLayout(alignment: .top, spacing: 32))
        } else {
            AnyLayout(VStackLayout(spacing: 18))
        }
    }

    /// Tap-to-copy code chip (the only hand-off for rooms without a share
    /// link), the share button and a hint, as one invite region.
    private var inviteRegion: some View {
        InviteCodePanel(
            roomCode: roomCode,
            inviteURL: inviteURL,
            strings: InviteCodeStrings(
                roomCodeLabel: Text("Room code"),
                copyHint: Text("Copies the room code"),
                copy: Text("Copy code"),
                copied: Text("Copied"),
                share: Text("Share invite link"),
                shareSubject: Text("Join my Preferans table"),
                shareMessage: Text("Join my Preferans table \(roomCode)"),
                hintWithLink: Text("Share this link so friends can join — or read them the code."),
                hintWithoutLink: Text("Tap the code to copy it, or read it to your friends.")
            ),
            ids: InviteCodeIDs(
                region: UIIdentifiers.waitingRoomInviteRegion,
                code: UIIdentifiers.onlineRoomCode,
                share: UIIdentifiers.onlineShareInvite
            )
        )
    }

    private var rosterRegion: some View {
        VStack(spacing: 18) {
            seatList
            if coordinator.isPublicTable { readinessControls }
            if coordinator.isHost {
                hostControls
            } else {
                waitingCaption
            }
            if coordinator.usesServerClub && club.status?.enabled == true {
                Button {
                    showClub = true
                } label: {
                    Label(ClubCopy.text(.title), systemImage: "crown")
                }
                .accessibilityIdentifier("online.club")
            }
            if let error = coordinator.errorText {
                Text(error)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.error)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier(UIIdentifiers.errorBanner)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(UIIdentifiers.waitingRoomRosterRegion)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Waiting room")
                    .font(.title3.bold())
                    .foregroundStyle(theme.textPrimary)
                // Two separate Text literals: a ternary inside Text() types as
                // String, not LocalizedStringKey, and silently opts the copy
                // out of localization.
                Group {
                    if coordinator.isHost {
                        if coordinator.isPublicTable { Text("Start when everyone has confirmed Ready.") }
                        else { Text("Invite friends, then start when everyone's seated.") }
                    } else {
                        Text("You're in. Hang tight for the host.")
                    }
                }
                .font(.caption)
                .foregroundStyle(theme.textMuted)
            }
            Spacer(minLength: 0)
            Button {
                showLeaveConfirm = true
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(theme.textPrimary, theme.shade.opacity(0.30))
                    .font(.title2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Leave table")
            .accessibilityIdentifier(UIIdentifiers.buttonLeaveTable)
        }
    }

    // MARK: - Seats

    private var seatList: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Seats")
            ForEach(Array(coordinator.rosterSeats.enumerated()), id: \.element.id) { index, seat in
                seatRow(index: index, seat: seat)
            }
        }
    }

    /// One combined element per seat: its identifier locates the row and its
    /// accessibility value is a stable occupancy token ("you" / "human" /
    /// "bot" / "open") tests can read without parsing visible copy.
    private func seatRow(index: Int, seat: WaitingRoomSeat) -> some View {
        WaitingSeatRow(
            seat: WaitingSeat(seat),
            strings: seatStrings,
            showsReadiness: coordinator.isPublicTable,
            accessibilityID: UIIdentifiers.waitingRoomSeat(index: index)
        )
    }

    private var seatStrings: WaitingSeatStrings {
        WaitingSeatStrings(
            you: Text("You"),
            joined: Text("Ready"),
            bot: Text("Bot"),
            open: Text("Open"),
            openSeat: coordinator.isPublicTable ? Text("Waiting for a player…") : Text("Waiting for a friend…"),
            ready: Text("Ready"),
            notReady: Text("Not ready")
        )
    }

    // MARK: - Host controls / waiting caption

    private var hostControls: some View {
        VStack(spacing: 10) {
            if hasOpenSeat && coordinator.isPublicTable {
                Button {
                    Task { await coordinator.addWaitingBot() }
                } label: {
                    Label("Add bot", systemImage: "cpu")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(!coordinator.canAddWaitingBot || isStarting)
                .accessibilityIdentifier("online.addWaitingBot")

                if !coordinator.canAddWaitingBot && !isStarting {
                    Text("Two players must be connected before you can add a bot.")
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }

            Button {
                guard !isStarting else { return }
                isStarting = true
                if !coordinator.startFirstDeal() {
                    isStarting = false
                }
            } label: {
                HStack {
                    Image(systemName: "play.fill")
                    Text("Start game")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.feltPrimary)
            .controlSize(.large)
            .disabled(!coordinator.canHostStart || isStarting)
            .accessibilityIdentifier(UIIdentifiers.onlineStartGame)

            if hasOpenSeat && !coordinator.isPublicTable {
                Button {
                    guard !isStarting else { return }
                    isStarting = true
                    Task { await coordinator.fillOpenSeatsWithBotsAndStart() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "cpu")
                            .foregroundStyle(theme.accentStrong)
                        Text("Fill empty seats with bots & start")
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.textPrimary)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.footnote)
                            .foregroundStyle(theme.textSecondary)
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)
                    .background(theme.shade.opacity(0.22), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .disabled(isStarting)
                .accessibilityIdentifier(UIIdentifiers.onlineFillWithBots)
            }

            if !coordinator.canHostStart {
                Group {
                    if coordinator.hasDisconnectedHumanSeat {
                        Text("A joined player must reconnect before the host can start.")
                    } else if coordinator.isPublicTable {
                        Text("Every seat must be filled and every human player must confirm Ready.")
                    } else {
                        Text("Start is available once every seat is filled — invite a friend or fill the empty seats with bots.")
                    }
                }
                    .font(.caption2)
                    .foregroundStyle(theme.textMuted)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var waitingCaption: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Waiting for the host to start…")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(UIIdentifiers.onlineWaitingForHost)
    }

    // MARK: - Helpers

    private var readinessControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let settings = coordinator.tableSettings {
                Text(LobbyFormat.variantDisplayName(settings.variant)).font(.headline)
                if settings.poolClosure == "tableTotal" { Text("Table pool total: \(settings.poolTarget)") }
                else { Text("Pulka per player: \(settings.displayedPoolTarget(playerCount: coordinator.rosterSeats.count))") }
                if let variant = settings.variant.flatMap(PreferansVariant.init(rawValue:)) {
                    Text(variant.summary).font(.caption).foregroundStyle(theme.textSecondary)
                }
            }
            Button {
                Task { await coordinator.setReady(!coordinator.isReady) }
            } label: {
                Group {
                    if coordinator.isUpdatingReadiness { ProgressView() }
                    else if coordinator.isReady { Label("Not ready", systemImage: "arrow.uturn.backward") }
                    else { Label("I'm ready", systemImage: "checkmark.circle") }
                }.frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.feltPrimary)
            .disabled(coordinator.isUpdatingReadiness || coordinator.transportStatus != .connected)
            .accessibilityIdentifier("online.confirmReady")
            Text("Confirm that you agree to these settings and have time to finish the pulka.")
                .font(.caption).foregroundStyle(theme.textSecondary)
        }
        .foregroundStyle(theme.textPrimary)
        .padding(14)
        .background(theme.shade.opacity(0.22), in: RoundedRectangle(cornerRadius: 12))
    }

    private var hasOpenSeat: Bool {
        coordinator.rosterSeats.contains { seat in
            if case .openWaiting = seat.occupancy { return true }
            return false
        }
    }

    private func sectionLabel(_ text: LocalizedStringKey) -> some View {
        EyebrowLabel(Text(text), textStyle: .caption2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension WaitingSeat {
    init(_ seat: WaitingRoomSeat) {
        let occupancy: WaitingSeat.Occupancy = switch seat.occupancy {
        case let .you(name): .you(name: name)
        case let .human(name): .human(name: name)
        case let .bot(name): .bot(name: name)
        case .openWaiting: .open
        }
        self.init(id: seat.player.rawValue, occupancy: occupancy, isReady: seat.isReady)
    }
}
