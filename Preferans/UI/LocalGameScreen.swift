import SwiftUI
import CardGameUI
import PreferansEngine

public struct LocalGameScreen: View {
    @ObservedObject public var model: GameViewModel
    @Environment(\.tableTheme) private var theme
    @AppStorage(SettingsKeys.revealAllHands) private var revealAllHands = false

    /// When non-nil, surfaces a "Leave table" affordance in the game header
    /// and a "Back to lobby" CTA on the game-over card so the user always
    /// has a one-tap exit from a local match.
    public var onLeaveTable: (() -> Void)?
    /// When non-nil, the game-over card shows a "Rematch" CTA. Lobby owns
    /// the closure since it has to spin up a new `GameViewModel`.
    public var onRematch: (() -> Void)?

    public init(
        model: GameViewModel,
        onLeaveTable: (() -> Void)? = nil,
        onRematch: (() -> Void)? = nil
    ) {
        self.model = model
        self.onLeaveTable = onLeaveTable
        self.onRematch = onRematch
    }

    public var body: some View {
        Group {
            if model.delegatedPlayback == .playingOut {
                ProgressView("Playing out the deal…")
                    .tint(theme.accentStrong)
                    .foregroundStyle(theme.textPrimary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .feltBackground()
            } else {
                table
                    .disabled(isChoosingPlayback)
                    .accessibilityHidden(isChoosingPlayback)
                    .overlay {
                        if case let .choosing(whister) = model.delegatedPlayback {
                            playbackChoice(whister: whister.rawValue)
                        }
                    }
            }
        }
        .overlay(alignment: .top) {
            if let error = model.displayableError {
                ErrorCapsule(Text(verbatim: error), accessibilityID: UIIdentifiers.errorBanner)
                    .padding(.top, 8)
            }
        }
        .onAppear { AppAnalytics.shared.track(.screen(.localTable)) }
    }

    private var table: some View {
        let projection = model.displayProjection(revealAll: revealAllHands)
        let advance: (() -> Void)? = model.requiresAdvanceTap ? { model.advance() } : nil
        let playOut: (() -> Void)? = model.delegatedPlayback == .watching ? { model.playOutDeal() } : nil
        return ProjectionGameScreen(
            projection: projection,
            eventLog: model.eventLog,
            recentEvents: model.recentEvents,
            botInsights: model.botInsights,
            pendingAdvance: model.pendingAdvance,
            idleHintActive: model.idleHintActive,
            isSpectating: model.isViewingBot,
            onSend: model.sendUserAction,
            onTapToAdvance: advance,
            onPlayOutDeal: playOut,
            onLeaveTable: onLeaveTable,
            onRematch: onRematch
        ) {
            if model.canInspectSeats {
                Section("View as") {
                    #if DEBUG
                    Toggle("Reveal all hands", isOn: $revealAllHands)
                    #endif
                    ForEach(model.engine.players, id: \.self) { player in
                        Button {
                            model.inspectSeat(player)
                        } label: {
                            if player == model.selectedViewer {
                                Label(player.rawValue, systemImage: "checkmark")
                            } else {
                                Text(player.rawValue)
                            }
                        }
                    }
                }
            }
        }
        .automaticCards(enabled: model.viewerPolicy != .followsActor) { turn in
            model.sendForcedCard(turn)
        }
    }

    private var isChoosingPlayback: Bool {
        if case .choosing = model.delegatedPlayback { return true }
        return false
    }

    private func playbackChoice(whister: String) -> some View {
        let panel = VStack(spacing: 12) {
            Text("\(whister) plays both hands")
                .font(.headline)
                .foregroundStyle(theme.textPrimary)
            Text("You passed. Watch the cards or go straight to the deal review.")
                .font(.subheadline)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: model.playOutDeal) {
                Label("Play out now", systemImage: "forward.end.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.feltPrimary)
            .accessibilityIdentifier(UIIdentifiers.playOutDeal)
            Button(action: model.watchDeal) {
                Label("Watch play", systemImage: "eye.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.feltSecondary)
            .accessibilityIdentifier(UIIdentifiers.watchDeal)
        }
        .multilineTextAlignment(.center)
        .padding(20)
        .frame(maxWidth: 380)
        .background(theme.backgroundMid, in: RoundedRectangle(cornerRadius: TableTheme.Radius.md))
        .overlay(RoundedRectangle(cornerRadius: TableTheme.Radius.md).strokeBorder(theme.accentStrong.opacity(0.4)))
        .padding(.horizontal, 16)
        .accessibilityAddTraits(.isModal)
        return ZStack {
            theme.shade.opacity(0.42).ignoresSafeArea()
            ViewThatFits(in: .vertical) {
                panel.fixedSize(horizontal: false, vertical: true)
                ScrollView { panel.padding(.vertical, 8) }
            }
        }
    }

}
