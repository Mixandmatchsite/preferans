import SwiftUI
import CardGameUI
import PreferansEngine

// MARK: - Your-games formatting helpers

enum LobbyFormat {
    /// Human label for a variant tag. Unknown tags are title-cased rather than
    /// dropped, so a future variant still reads sensibly before it's mapped.
    static func variantDisplayName(_ raw: String?) -> String {
        switch raw {
        case "odesa": return String(localized: "Vienna")
        case "wien":  return String(localized: "Prague")
        case "thessaloniki": return String(localized: "Berlin")
        case let other?: return other.capitalized
        case nil: return String(localized: "Preferans")
        }
    }
}

// MARK: - Finished-game result sheet

/// Read-only summary for a finished online game: winner + each seat's final
/// zero-sum balance. "Summaries only" per the lobby spec — no deal replay.
struct OnlineGameSummarySheet: View {
    let game: OnlineGameSummary

    var body: some View {
        GameResultSheet(
            title: Text("Game result"),
            winnerLine: game.winnerName.map { Text("Won by \($0)") },
            sectionTitle: Text("Final balances"),
            rows: game.peers.map { peer in
                GameResultSheet.Row(
                    id: peer.playerID.rawValue,
                    name: peer.displayName,
                    balance: game.result?.finalBalances?[peer.playerID.rawValue],
                    isBot: peer.isBotSeat,
                    isWinner: game.result?.winner == peer.playerID
                )
            },
            doneTitle: Text("Done")
        )
    }
}
