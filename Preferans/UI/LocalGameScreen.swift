import SwiftUI
import CardGameUI
import PreferansEngine

public struct LocalGameScreen: View {
    @ObservedObject public var model: GameViewModel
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
        let projection = model.displayProjection(revealAll: revealAllHands)
        ProjectionGameScreen(
            projection: projection,
            eventLog: model.eventLog,
            recentEvents: model.recentEvents,
            botInsights: model.botInsights,
            pendingAdvance: model.pendingAdvance,
            idleHintActive: model.idleHintActive,
            isSpectating: model.isViewingBot,
            onSend: model.sendUserAction,
            onTapToAdvance: model.advance,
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
        .overlay(alignment: .top) {
            if let error = model.displayableError {
                ErrorCapsule(Text(verbatim: error), accessibilityID: UIIdentifiers.errorBanner)
                    .padding(.top, 8)
            }
        }
        .onAppear { AppAnalytics.shared.track(.screen(.localTable)) }
    }

}
