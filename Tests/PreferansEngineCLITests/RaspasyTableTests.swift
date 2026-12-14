import Foundation
import Testing
import PreferansEngine

struct RaspasyTableTests {
    @Test(arguments: [3, 4])
    func tableShowsOnlyTheOpeningCardAndRotatesHands(count: Int) throws {
        let players: [PlayerID] = Array(["north", "east", "south", "west"].prefix(count))
        var engine = try PreferansEngine(players: players, rules: .sochi, firstDealer: players[count - 1])
        let deck = Array(Deck.standard32.reversed())
        let tableID = UUID()
        for deal in players.indices {
            _ = try engine.apply(.startDeal(dealer: nil, deck: deck))
            guard case let .bidding(opening) = engine.state else {
                Issue.record("Expected an auction")
                return
            }
            #expect(opening.currentPlayer == players[deal])
            #expect(opening.dealer == players[(deal + count - 1) % count])
            while case let .bidding(bid) = engine.state {
                _ = try engine.apply(.bid(player: bid.currentPlayer, call: .pass))
            }
            for _ in 0..<30 {
                guard case let .playing(play) = engine.state else {
                    Issue.record("Expected an all-pass trick")
                    return
                }
                let trick = play.completedTricks.count
                if play.currentTrick.isEmpty && trick <= 2 {
                    #expect(play.currentPlayer == players[deal])
                }
                for policy in [ProjectionPolicy.online, .localDebug] {
                    let projection = PlayerProjectionBuilder.projection(
                        for: play.currentPlayer, tableID: tableID, sequence: 0, engine: engine, policy: policy
                    )
                    let expected: [ProjectedCard] = trick < 2 ? [.known(opening.talon[trick])] : []
                    #expect(projection.tableTalon == expected)
                    for index in players.indices {
                        #expect(projection.handNumber(for: players[index]) == (index - deal + count) % count + 1)
                    }
                }
                let card = try #require(engine.legalCards(for: play.currentPlayer).first)
                _ = try engine.apply(.playCard(player: play.currentPlayer, card: card))
            }
        }
    }
}
