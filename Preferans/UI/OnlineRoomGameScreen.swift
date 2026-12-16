import SwiftUI
import CardGameUI
import PreferansEngine

public struct OnlineRoomGameScreen<Coordinator: OnlineGamePresenting>: View {
    @Environment(\.tableTheme) private var theme

    @ObservedObject public var coordinator: Coordinator
    public var roomCode: String
    public var inviteURL: URL?
    public var onLeaveTable: () -> Void
    @State private var awaitingForcedPlay: ForcedCardTurn?
    @State private var acknowledgedFrame: PlayerGameProjection?
    @State private var forcedHold: PendingAdvance?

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
        // No screen-level identifier on this Group: it has a single child, so
        // an identifier here would collapse onto and shadow the child's own id
        // (`screenWaitingRoom` / `screenGame`). Each branch carries its own.
        Group {
            if isLiveTable, let projection = coordinator.projection {
                liveTable(
                    projection: acknowledgedFrame ?? coordinator.displayProjection ?? projection,
                    authoritativeProjection: projection
                )
            } else {
                // Pre-first-deal: the waiting room owns seat occupancy + the
                // prominent invite share, and (for the host) the Start gate.
                OnlineWaitingRoomView(
                    coordinator: coordinator,
                    roomCode: roomCode,
                    inviteURL: inviteURL,
                    onLeaveTable: onLeaveTable
                )
            }
        }
        .onChange(of: coordinator.projection) { _, next in
            guard let next, next.tableID == (acknowledgedFrame?.tableID ?? next.tableID),
                  next.viewer == (acknowledgedFrame?.viewer ?? next.viewer) else {
                clearLocalHold()
                return
            }
            guard let turn = awaitingForcedPlay, next.sequence != turn.sequence else { return }
            awaitingForcedPlay = nil
            guard turn.isAcknowledged(by: next) else { return }
            let frame = coordinator.displayProjection ?? next
            guard case .playing = frame.phase else { return }
            guard let hold = coordinator.pendingAdvance ?? turn.acknowledgementHold else { return }
            // The coordinator already applied a completed-trick freeze; don't roll its score back twice.
            acknowledgedFrame = coordinator.pendingAdvance == nil ? frame.applyingAdvanceFreeze(hold) : frame
            forcedHold = hold
        }
        .onChange(of: roomCode) { clearLocalHold() }
        .onChange(of: coordinator.transportStatus) {
            if coordinator.transportStatus != .connected { clearLocalHold() }
        }
        .overlay(alignment: .top) {
            VStack(spacing: 6) {
                connectionStatusBanner
                if coordinator.isSubmitting {
                    connectionBanner("Sending move…", systemImage: "arrow.up.circle", color: .secondary)
                }
                if let error = coordinator.errorText {
                    ErrorCapsule(Text(verbatim: error), accessibilityID: UIIdentifiers.errorBanner)
                }
            }
            .padding(.top, 8)
            .animation(.default, value: coordinator.liveness)
            .animation(.default, value: coordinator.transportStatus)
        }
    }

    /// The live table is up once the host has dealt the first hand
    /// (`sequence >= 1`). At sequence 0 we're still in the waiting room; any
    /// non-`waitingForDeal` phase at seq 0 shouldn't happen, but fail toward the
    /// live table rather than trapping the user in the lobby.
    private var isLiveTable: Bool {
        guard let projection = coordinator.projection else { return false }
        if projection.sequence >= 1 { return true }
        if case .waitingForDeal = projection.phase { return false }
        return true
    }

    private func liveTable(
        projection: PlayerGameProjection,
        authoritativeProjection: PlayerGameProjection
    ) -> some View {
        ZStack {
            ProjectionGameScreen(
                projection: projection,
                eventLog: coordinator.eventLog,
                recentEvents: coordinator.recentEvents,
                botInsights: coordinator.botInsights,
                pendingAdvance: forcedHold ?? coordinator.pendingAdvance,
                onSend: coordinator.send,
                onTapToAdvance: localAdvanceAction,
                onLeaveTable: onLeaveTable,
                leaveTableMessage: "You can return to this game from Your games in the lobby.",
                extraMenu: {
                    RoomMenuSection(
                        title: Text("Room"),
                        roomCode: roomCode,
                        copyTitle: Text("Copy code \(roomCode)"),
                        inviteURL: inviteURL,
                        shareTitle: Text("Share invite"),
                        shareSubject: Text("Join my Preferans table"),
                        shareMessage: Text("Join my Preferans table \(roomCode)"),
                        shareID: UIIdentifiers.onlineShareInvite
                    )
                }
            )
            .automaticCards(enabled: canSendForcedCard) { turn in sendForcedCard(turn) }
            onlineFlowState(projection: authoritativeProjection)
        }
        // No screen-level id here: it would propagate onto the inner
        // ProjectionGameScreen and shadow its `screenGame` id. The live table
        // is identified by `screenGame`; the pre-deal state by `screenWaitingRoom`.
    }

    private var canSendForcedCard: Bool {
        coordinator.transportStatus == .connected && !coordinator.isSubmitting && forcedHold == nil
    }

    private var localAdvanceAction: (() -> Void)? {
        guard forcedHold != nil else { return nil }
        return { clearLocalHold() }
    }

    private func sendForcedCard(_ turn: ForcedCardTurn) {
        guard canSendForcedCard, coordinator.pendingAdvance == nil,
              let current = coordinator.projection, ForcedCardTurn(current) == turn else { return }
        // The coordinator already holds the complete last trick on a timer.
        awaitingForcedPlay = turn.isFinalTrick ? nil : turn
        coordinator.send(turn.action)
    }

    private func clearLocalHold() {
        awaitingForcedPlay = nil
        acknowledgedFrame = nil
        forcedHold = nil
    }

    @ViewBuilder
    private var connectionStatusBanner: some View {
        if coordinator.transportStatus == .seatTakenOver {
            connectionBanner(
                "Opened on another device — this table is read-only here.",
                systemImage: "iphone.gen2.radiowaves.left.and.right",
                color: theme.warning
            )
        } else if coordinator.transportStatus == .reconnecting {
            connectionBanner("Reconnecting…", systemImage: "wifi.exclamationmark", color: theme.warning)
        } else if !coordinator.isHost, coordinator.liveness == .hostUnreachable {
            connectionBanner("Recovering host…", systemImage: "arrow.triangle.2.circlepath", color: theme.warning)
        }
    }

    private func connectionBanner(
        _ text: LocalizedStringKey,
        systemImage: String,
        color: Color
    ) -> some View {
        ConnectionStatusBanner(
            Text(text),
            systemImage: systemImage,
            tint: color,
            accessibilityLabel: Text("Connection status"),
            accessibilityID: UIIdentifiers.connectionBanner
        )
    }

    /// Machine-readable room state for UI tests: a 1 pt node XCUITest treats as on screen.
    private func onlineFlowState(projection: PlayerGameProjection) -> some View {
        AccessibilityProbe(
            Text("room=\(roomCode) viewer=\(projection.viewer.rawValue) sequence=\(projection.sequence) phase=\(projection.phase.token)"),
            accessibilityID: UIIdentifiers.onlineFlowState,
            label: Text("Online flow state"),
            value: Text("room \(roomCode), viewer \(projection.viewer.rawValue), sequence \(projection.sequence), phase \(projection.phase.token)"),
            footprint: .pixel(opacity: 0.01, clipped: false)
        )
        .font(.caption2)
    }

}
