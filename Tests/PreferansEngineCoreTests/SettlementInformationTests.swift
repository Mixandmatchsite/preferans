import XCTest
@testable import PreferansEngine

final class SettlementInformationTests: XCTestCase {
    private let players: [PlayerID] = ["north", "east", "south"]
    private var kinds: [PlayKind] {
        [
            .misere(.init(declarer: "north")),
            .game(.init(declarer: "north", contract: GameContract(6, .noTrump),
                        defenders: ["east", "south"], whisters: ["east"],
                        defenderPlayMode: .open, whistCalls: []))
        ]
    }

    func testLastTrickSuggestionsDoNotExposeTheDeclarersHiddenCard() throws {
        for kind in kinds {
            let first = try lastTrick(kind: kind)
            let second = try swappingHiddenQueenAndAce(in: first)
            let state = try playing(first)
            let alternative = try playing(second)
            XCTAssertEqual(state.hands["east"], [Card(.hearts, .ten)])
            XCTAssertEqual(state.hands["south"], [Card(.hearts, .king)])
            XCTAssertEqual(state.hands["north"], [Card(.hearts, .queen)])
            XCTAssertEqual(alternative.hands["north"], [Card(.hearts, .ace)])
            XCTAssertEqual(state.leader, "south")
            let queenOutcome = try XCTUnwrap(first.forcedSettlement(in: state))
            let aceOutcome = try XCTUnwrap(second.forcedSettlement(in: alternative))
            XCTAssertEqual(queenOutcome.finalTrickCounts["south"], state.trickCounts["south"]! + 1)
            XCTAssertEqual(aceOutcome.finalTrickCounts["north"], state.trickCounts["north"]! + 1)

            let tableID = UUID()
            let firstProjection = PlayerProjectionBuilder.projection(
                for: "east", tableID: tableID, sequence: 27, engine: first, policy: .online
            )
            let secondProjection = PlayerProjectionBuilder.projection(
                for: "east", tableID: tableID, sequence: 27, engine: second, policy: .online
            )
            XCTAssertEqual(firstProjection.seats, secondProjection.seats)
            XCTAssertEqual(firstProjection.legal.settlementOptions, secondProjection.legal.settlementOptions,
                           "A suggested split must not reveal whether the hidden last card is the ace")
        }
    }

    func testBotRejectsAnUncertainFinalSplitInBothHiddenWorlds() async throws {
        for kind in kinds {
            let first = try lastTrick(kind: kind)
            let settlement = try XCTUnwrap(first.forcedSettlement(in: playing(first)))
            for var engine in [first, try swappingHiddenQueenAndAce(in: first)] {
                _ = try engine.apply(.proposeSettlement(player: "north", settlement: settlement))
                XCTAssertEqual(engine.state.currentActor, "east")
                let decision = await HeuristicStrategy().decide(snapshot: engine.snapshot, viewer: "east")
                XCTAssertEqual(decision, .rejectSettlement(player: "east"),
                               "A defender cannot know whether north kept the queen or ace of hearts")
            }
        }
    }

    func testDeclarerCanUseEveryExposedHandAndTheirOwnDiscard() throws {
        for kind in kinds {
            let first = try lastTrick(kind: kind)
            for engine in [first, try swappingHiddenQueenAndAce(in: first)] {
                let state = try playing(engine)
                XCTAssertEqual(engine.forcedSettlement(in: state, knownTo: "north"),
                               engine.forcedSettlement(in: state))
                XCTAssertNil(engine.forcedSettlement(in: state, knownTo: "east"))
            }
        }
    }

    func testDefenderAcceptsWhenEveryPossibleHiddenCardLoses() async throws {
        for kind in kinds {
            var engine = try lastTrick(kind: kind, defenderHasAce: true)
            let state = try playing(engine)
            // South's exposed A♥ beats each possible concealed Q♥ / K♥ / 7♥.
            let forced = try XCTUnwrap(engine.forcedSettlement(in: state, knownTo: "east"))
            XCTAssertEqual(forced.finalTrickCounts["south"], state.trickCounts["south"]! + 1)
            _ = try engine.apply(.proposeSettlement(player: "north", settlement: forced))
            let decision = await HeuristicStrategy().decide(snapshot: engine.snapshot, viewer: "east")
            XCTAssertEqual(decision, .acceptSettlement(player: "east"))
        }
    }

    func testTenTrickVerificationUsesTheDeclarersExposedHand() throws {
        let kind = PlayKind.game(.init(declarer: "north", contract: GameContract(10, .noTrump),
                                      defenders: ["east", "south"], whisters: [],
                                      defenderPlayMode: .open, whistCalls: []))
        let engine = try lastTrick(kind: kind)
        let state = try playing(engine)
        for viewer in players {
            XCTAssertEqual(engine.forcedSettlement(in: state, knownTo: viewer),
                           engine.forcedSettlement(in: state))
        }
    }

    /// Nine legal tricks leave Q♥ / 10♥ / K♥, with south on lead. A♥ and
    /// 7♥ were the public talon and are now north's private discard. Swapping
    /// Q♥ with A♥ preserves every observed play while changing the winner.
    private func lastTrick(kind: PlayKind, defenderHasAce: Bool = false, completed: Int = 9) throws -> PreferansEngine {
        var hands: [PlayerID: [Card]] = [
            "north": [.init(.spades, .ten), .init(.spades, .ace), .init(.hearts, .queen),
                      .init(.diamonds, .jack), .init(.diamonds, .ten), .init(.spades, .queen),
                      .init(.spades, .seven), .init(.clubs, .nine), .init(.clubs, .king), .init(.hearts, .nine)],
            "east": [.init(.diamonds, .eight), .init(.diamonds, .queen), .init(.hearts, .ten),
                     .init(.diamonds, .ace), .init(.spades, .nine), .init(.diamonds, .king),
                     .init(.spades, .jack), .init(.hearts, .eight), .init(.spades, .king), .init(.diamonds, .nine)],
            "south": [.init(.clubs, .ten), .init(.hearts, .king), .init(.clubs, .eight),
                      .init(.clubs, .jack), .init(.clubs, .ace), .init(.diamonds, .seven),
                      .init(.clubs, .seven), .init(.spades, .eight), .init(.clubs, .queen), .init(.hearts, .jack)]
        ]
        var talon = [Card(.hearts, .ace), Card(.hearts, .seven)]
        if defenderHasAce {
            hands["south"] = hands["south"]?.map {
                $0 == Card(.hearts, .king) ? Card(.hearts, .ace) : $0
            }
            talon = [Card(.hearts, .king), Card(.hearts, .seven)]
        }
        let state = PlayingState(dealer: "south", activePlayers: players, hands: hands,
                                 talon: talon, discard: talon, leader: "north", currentPlayer: "north", kind: kind)
        var engine = try PreferansEngine(snapshot: .init(
            players: players, rules: .sochi, state: .playing(state),
            score: ScoreSheet(players: players), nextDealer: "north"
        ))
        for _ in 0..<(completed * 3) {
            let state = try playing(engine)
            let controller = engine.controllingActor(of: state.currentPlayer)
            let card = try XCTUnwrap(engine.legalCards(for: controller).min())
            _ = try engine.apply(.playCard(player: state.currentPlayer, card: card))
        }
        return engine
    }

    // Same visible eight-card hands as the tablet report. The human holds
    // six remaining trumps and two losers; the actual discard is not public.
    private func eightHearts(claim: Int) throws -> PreferansEngine {
        let hands: [PlayerID: [Card]] = [
            "north": Rank.allCases.map { Card(.hearts, $0) } + [.init(.spades, .ten), .init(.diamonds, .seven)],
            "east": [.init(.clubs, .seven), .init(.clubs, .eight), .init(.clubs, .king),
                     .init(.diamonds, .eight), .init(.diamonds, .ten), .init(.diamonds, .queen),
                     .init(.spades, .eight), .init(.spades, .jack), .init(.spades, .king), .init(.spades, .ace)],
            "south": [.init(.clubs, .ten), .init(.clubs, .jack), .init(.clubs, .nine), .init(.clubs, .queen),
                      .init(.diamonds, .nine), .init(.diamonds, .jack), .init(.diamonds, .king),
                      .init(.spades, .seven), .init(.spades, .nine), .init(.spades, .queen)]
        ]
        let talon = [Card(.clubs, .ace), Card(.diamonds, .ace)]
        let game = GamePlayContext(declarer: "north", contract: GameContract(8, .suit(.hearts)),
                                   defenders: ["east", "south"], whisters: ["east"],
                                   defenderPlayMode: .open, whistCalls: [])
        let state = PlayingState(dealer: "south", activePlayers: players, hands: hands, talon: talon,
                                 discard: talon, leader: "north", currentPlayer: "north", kind: .game(game))
        var engine = try PreferansEngine(snapshot: .init(
            players: players, rules: .sochi, state: .playing(state),
            score: ScoreSheet(players: players), nextDealer: "north"
        ))
        for i in 0..<2 {
            for player in players {
                let hand = try XCTUnwrap(hands[player])
                _ = try engine.apply(.playCard(player: player, card: hand[i]))
            }
        }
        let settlement = TrickSettlement(target: "north", targetTricks: claim,
                                         finalTrickCounts: ["north": claim, "east": 1, "south": 9 - claim])
        _ = try engine.apply(.proposeSettlement(player: "north", settlement: settlement))
        return engine
    }

    func testLocalClaimProvesSixMoreTricksNotSeven() async throws {
        var engine = try eightHearts(claim: 8)
        let bot = HeuristicStrategy()
        let normal = await bot.decide(snapshot: engine.snapshot, viewer: "east")
        XCTAssertEqual(normal, .acceptSettlement(player: "east"))
        let accepted = await bot.respondToLocalClaim(snapshot: engine.snapshot, declarer: "north", whister: "east")
        XCTAssertEqual(accepted?.action, .acceptSettlement(player: "east"))
        _ = try engine.apply(XCTUnwrap(accepted?.action))
        guard case let .dealFinished(result) = engine.state else { return XCTFail("Expected scoring") }
        XCTAssertEqual(result.trickCounts["north"], 8)
        XCTAssertEqual(result.completedTricks.count, 2)
        XCTAssertEqual(result.exchange?.declarer, "north")
        XCTAssertEqual(result.exchange?.discard, [Card(.clubs, .ace), Card(.diamonds, .ace)])
        XCTAssertEqual(result.initialHands?["north"]?.count, 10)

        let overclaim = try eightHearts(claim: 9)
        let proof = await bot.respondToLocalClaim(snapshot: overclaim.snapshot, declarer: "north", whister: "east")
        XCTAssertNil(proof)
        let decision = await bot.decide(snapshot: overclaim.snapshot, viewer: "east")
        XCTAssertEqual(decision, .rejectSettlement(player: "east"))
    }

    func testClaimCannotPoolIndividuallyScoredTricks() throws {
        var snapshot = try eightHearts(claim: 8).snapshot
        snapshot.rules.singleWhistScoring = .ownHandOnly
        let engine = try PreferansEngine(snapshot: snapshot)
        XCTAssertFalse(engine.canSettleOpenGame(try playing(engine), knownTo: "north"))
    }

    func testClaimProofMatchesExhaustiveLegalPlay() throws {
        // Independent reference: play all legal continuations through the
        // normal reducer, without using the solver's card masks or pruning.
        func bestTotal(_ engine: PreferansEngine) throws -> Int {
            if case let .dealFinished(result) = engine.state { return result.trickCounts["north"] ?? 0 }
            let player = try playing(engine).currentPlayer
            let totals = try engine.legalCards(for: engine.controllingActor(of: player)).map { card in
                var next = engine
                _ = try next.apply(.playCard(player: player, card: card))
                return try bestTotal(next)
            }
            return try XCTUnwrap(player == "north" ? totals.max() : totals.min())
        }

        for strain in [Strain.noTrump, .suit(.hearts), .suit(.clubs)] {
            let game = GamePlayContext(declarer: "north", contract: GameContract(6, strain),
                                       defenders: ["east", "south"], whisters: ["east"],
                                       defenderPlayMode: .open, whistCalls: [])
            let engine = try lastTrick(kind: .game(game), completed: 7)
            let best = try bestTotal(engine)
            for extra in 0...3 {
                var proposal = engine
                var counts = try playing(engine).trickCounts
                counts["north", default: 0] += extra
                counts["east", default: 0] += 3 - extra
                let total = try XCTUnwrap(counts["north"])
                let split = TrickSettlement(target: "north", targetTricks: total, finalTrickCounts: counts)
                _ = try proposal.apply(.proposeSettlement(player: "north", settlement: split))
                XCTAssertEqual(proposal.canSettleOpenGame(try playing(proposal), knownTo: "north"),
                               total <= best, "Strain: \(strain), offered: \(total), best: \(best)")
            }
        }
    }

    private func swappingHiddenQueenAndAce(in engine: PreferansEngine) throws -> PreferansEngine {
        var state = try playing(engine)
        state.hands["north"] = [Card(.hearts, .ace)]
        state.discard = [Card(.hearts, .queen), Card(.hearts, .seven)]
        var snapshot = engine.snapshot
        snapshot.state = .playing(state)
        return try PreferansEngine(snapshot: snapshot)
    }

    private func playing(_ engine: PreferansEngine) throws -> PlayingState {
        guard case let .playing(state) = engine.state else {
            throw NSError(domain: "Expected playing state", code: 1)
        }
        return state
    }
}
