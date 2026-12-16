import Clocks
import Combine
import Dependencies
import XCTest
@testable import PreferansApp
@testable import PreferansEngine

@MainActor
final class GameViewModelTapAdvanceTests: AppTestCase {
    private static let sixSpades = ContractBid.game(GameContract(6, .suit(.spades)))

    private func makeModel(viewerPolicy: ViewerPolicy = .pinned("north")) throws -> GameViewModel {
        try GameViewModel(
            players: ["north", "east", "south"],
            rules: .sochi,
            firstDealer: "south",
            viewerPolicy: viewerPolicy,
            dealSource: ScriptedDealSource(decks: DealScenario.northBidsSpadesSix.decks)
        )
    }

    private func driveToPlay(_ model: GameViewModel, defenderMode: DefenderPlayMode? = nil) {
        model.startDeal()
        model.send(.bid(player: "north", call: .bid(Self.sixSpades)))
        model.send(.bid(player: "east", call: .pass))
        model.send(.bid(player: "south", call: .pass))
        guard case let .awaitingDiscard(exchange) = model.engine.state else {
            return XCTFail("expected awaitingDiscard, got \(model.engine.state.description)")
        }
        model.send(.discard(player: "north", cards: exchange.talon))
        model.send(.declareContract(player: "north", contract: GameContract(6, .suit(.spades))))
        model.send(.whist(player: "east", call: .whist))
        model.send(.whist(player: "south", call: defenderMode == nil ? .whist : .pass))
        if let defenderMode { model.send(.chooseDefenderMode(player: "east", mode: defenderMode)) }
    }

    private func botDefense(mode: DefenderPlayMode = .open) throws -> GameViewModel {
        let model = try makeModel(viewerPolicy: .pinned("south"))
        let bot = HeuristicStrategy(planner: CardPlayPlanner(samples: 1))
        model.botStrategies = ["north": bot, "east": bot]
        model.botMoveDelay = BotPacing.instant
        driveToPlay(model, defenderMode: mode)
        XCTAssertNil(model.lastError)
        return model
    }

    func testOnlyDelegatedBotDefenseOffersPlayback() throws {
        let closed = try botDefense(mode: .closed)
        XCTAssertNil(closed.delegatedPlayback)
        let humanDeclarer = try makeModel(viewerPolicy: .pinned("south"))
        humanDeclarer.botStrategies["east"] = InertStrategy()
        driveToPlay(humanDeclarer, defenderMode: .open)
        XCTAssertNil(humanDeclarer.delegatedPlayback)
        let active = try makeModel(viewerPolicy: .pinned("north"))
        active.botStrategies = ["south": InertStrategy(), "east": InertStrategy()]
        driveToPlay(active, defenderMode: .open)
        XCTAssertNil(active.delegatedPlayback)
    }

    private func finishedPlayback(_ model: GameViewModel) async throws -> DealResult {
        let done = XCTestExpectation(description: "Bot deal finished")
        let token = model.$delegatedPlayback.first(where: { $0 == nil }).sink { _ in done.fulfill() }
        defer { token.cancel() }
        let outcome = await XCTWaiter.fulfillment(of: [done], timeout: 5)
        XCTAssertEqual(outcome, .completed)
        let result = try XCTUnwrap({ () -> DealResult? in
            guard case let .dealFinished(result) = model.engine.state else { return nil }
            return result
        }(), "Expected a scored deal after playback")
        XCTAssertNil(model.delegatedPlayback)
        XCTAssertNil(model.lastError)
        XCTAssertEqual(result.completedTricks.count, 10)
        XCTAssertNil(result.settlement)
        return result
    }

    func testPlayOutAndWatchUseIdenticalBotMovesAndScore() async throws {
        let fast = try botDefense()
        XCTAssertEqual(fast.delegatedPlayback, .choosing(whister: "east"))
        fast.playOutDeal()
        let result = try await finishedPlayback(fast)
        XCTAssertNil(fast.pendingAdvance)
        XCTAssertTrue(result.shouldRevealCards)
        let watched = try botDefense()
        watched.watchDeal()
        let watchedResult = try await finishedPlayback(watched)
        XCTAssertEqual(result, watchedResult)
        fast.startDeal()
        XCTAssertNil(fast.delegatedPlayback)
        XCTAssertEqual(fast.botMoveDelay, BotPacing.instant)
    }

    func testWatchWaitsForChoiceSlowsCardsAndCanSwitchToPlayOut() async throws {
        let clock = TestClock()
        try await withDependencies {
            $0.continuousClock = clock
        } operation: {
            let model = try botDefense()
            await clock.advance(by: .seconds(10))
            XCTAssertEqual(model.delegatedPlayback, .choosing(whister: "east"))
            XCTAssertTrue(model.displayProjection().currentTrick.isEmpty)
            let firstCard = XCTestExpectation(description: "First watched card")
            let token = model.$engine.first { engine in
                guard case let .playing(play) = engine.state else { return false }
                return play.currentTrick.count == 1
            }.sink { _ in firstCard.fulfill() }
            defer { token.cancel() }
            model.watchDeal()
            await clock.advance(by: .milliseconds(1499))
            XCTAssertTrue(model.displayProjection().currentTrick.isEmpty)
            await clock.advance(by: .milliseconds(1))
            let outcome = await XCTWaiter.fulfillment(of: [firstCard], timeout: 2)
            XCTAssertEqual(outcome, .completed)
            let lead = try XCTUnwrap(model.displayProjection().currentTrick.first)
            model.playOutDeal()
            let result = try await finishedPlayback(model)
            XCTAssertEqual(result.completedTricks.first?.plays.first, lead)
            XCTAssertNil(model.pendingAdvance)
        }
    }

    func testDelegatedPasserDoesNotConfirmTricksButClosedPasserDoes() throws {
        for mode in [DefenderPlayMode.open, .closed] {
            let model = try makeModel(viewerPolicy: .pinned("south"))
            driveToPlay(model, defenderMode: mode)
            model.send(.playCard(player: "north", card: Card(.spades, .ace)))
            model.send(.playCard(player: "east", card: Card(.spades, .seven)))
            model.send(.playCard(player: "south", card: Card(.clubs, .seven)))
            XCTAssertNil(model.lastError)
            XCTAssertEqual(model.requiresAdvanceTap, mode == .closed)
            XCTAssertEqual(model.displayProjection().currentTrick.count, 3)
        }
    }

    func testDelegatedPasserSeesEveryClosingCardForOneAndAHalfSeconds() async throws {
        let clock = TestClock()
        try await withDependencies {
            $0.continuousClock = clock
        } operation: {
            try await verifyDelegatedTricks(clock: clock)
        }
    }

    private func verifyDelegatedTricks(clock: TestClock<Duration>) async throws {
        let model = try makeModel(viewerPolicy: .pinned("south"))
        driveToPlay(model, defenderMode: .open)
        model.botStrategies = ["north": InertStrategy(), "east": InertStrategy()]
        model.botMoveDelay = .seconds(60)
        model.idleHintDelay = .zero

        for index in 0..<10 {
            var cards: [CardPlay] = []
            for _ in 0..<3 {
                guard case let .playing(play) = model.engine.state else { return XCTFail("Expected play") }
                let seat = play.currentPlayer
                let actor = model.engine.controllingActor(of: seat)
                let card = try XCTUnwrap(model.engine.legalCards(for: actor).min())
                cards.append(CardPlay(player: seat, card: card))
                model.send(.playCard(player: seat, card: card))
                XCTAssertNil(model.lastError)
                if cards.count < 3 { XCTAssertNil(model.pendingAdvance) }
            }
            XCTAssertNotNil(model.pendingAdvance?.trickWinner)
            XCTAssertFalse(model.requiresAdvanceTap)
            XCTAssertFalse(model.idleHintActive)
            model.advance() // A stray tap must not sweep the cards early.
            await clock.advance(by: .milliseconds(1499))
            let frame = model.displayProjection()
            guard case .playing = frame.phase else { return XCTFail("Result appeared too soon") }
            XCTAssertEqual(frame.completedTrickCount, index)
            XCTAssertEqual(frame.currentTrick, cards)
            await clock.advance(by: .milliseconds(1))
            await Task.yield()
            XCTAssertNil(model.pendingAdvance)
            XCTAssertTrue(model.displayProjection().currentTrick.isEmpty)
        }
        guard case .dealFinished = model.displayProjection().phase else { return XCTFail("Expected result") }
    }

    func testOnlyLegalCardPlaysOnceThenHoldsUntilTap() throws {
        let model = try makeModel(viewerPolicy: .pinned("east"))
        driveToPlay(model)
        XCTAssertNil(ForcedCardTurn(model.projection()))
        model.send(.playCard(player: "north", card: Card(.spades, .ace)))
        XCTAssertNil(ForcedCardTurn(model.projection()), "East still has two spades")
        model.send(.playCard(player: "east", card: Card(.spades, .seven)))
        model.send(.playCard(player: "south", card: Card(.clubs, .seven)))
        model.advance()
        model.send(.playCard(player: "north", card: Card(.spades, .king)))
        let only = try XCTUnwrap(ForcedCardTurn(model.projection()))
        XCTAssertEqual(only.play.card, Card(.spades, .eight))
        model.sendForcedCard(only)
        XCTAssertNil(model.lastError)
        XCTAssertTrue(only.isAcknowledged(by: model.projection()))
        XCTAssertNotNil(model.pendingAdvance, "An active player's automatic play waits for one tap")
        let sequence = model.projection().sequence
        model.advance()
        model.sendForcedCard(only)
        XCTAssertEqual(model.projection().sequence, sequence, "A stale automatic move cannot replay")
        XCTAssertNil(model.pendingAdvance)
    }

    /// Drives the scripted deal into a misère, where every seat at the table
    /// may offer a settlement. A misère has no whist phase, so play begins
    /// straight after the declarer discards.
    private func driveToMiserePlay(_ model: GameViewModel) {
        model.tapToAdvanceEnabled = false
        model.startDeal()
        model.send(.bid(player: "north", call: .bid(.misere)))
        model.send(.bid(player: "east", call: .pass))
        model.send(.bid(player: "south", call: .pass))
        guard case let .awaitingDiscard(exchange) = model.engine.state else {
            return XCTFail("expected awaitingDiscard, got \(model.engine.state.description)")
        }
        model.send(.discard(player: "north", cards: exchange.talon))
    }

    func testMidTrickAllHumanPlayDoesNotFireTheGate() throws {
        let model = try makeModel()
        driveToPlay(model)

        model.send(.playCard(player: "north", card: Card(.spades, .ace)))

        XCTAssertNil(model.pendingAdvance,
                     "all-human mid-trick play should not freeze the felt — the device passes naturally")
    }

    func testDefenderCannotInspectMisereDeclarerEvenWithRevealPreference() throws {
        let model = try makeModel(viewerPolicy: .pinned("east"))
        model.botMoveDelay = .seconds(60)
        model.botStrategies = ["north": InertStrategy(), "south": InertStrategy()]
        driveToMiserePlay(model)
        XCTAssertFalse(model.canInspectSeats)
        model.inspectSeat("north")
        XCTAssertEqual(model.selectedViewer, "east")
        let lead = try XCTUnwrap(model.engine.legalCards(for: "north").first)
        model.send(.playCard(player: "north", card: lead))
        let visible = model.displayProjection(revealAll: true)
        let declarer = try XCTUnwrap(visible.seats.first { $0.player == "north" })
        XCTAssertEqual(declarer.hand, Array(repeating: .hidden, count: 9))
        XCTAssertEqual(visible.discard, [.hidden, .hidden])
        XCTAssertEqual(visible.currentTrick.first?.card, lead)
        let otherDefender = try XCTUnwrap(visible.seats.first { $0.player == "south" })
        XCTAssertEqual(otherDefender.hand.compactMap(\.knownCard).count, 10)
    }

    func testAllBotDemoCanStillInspectAnotherSeat() throws {
        let model = try makeModel()
        model.botMoveDelay = .seconds(60)
        model.botStrategies = ["north": InertStrategy(), "east": InertStrategy(), "south": InertStrategy()]
        model.startDeal()
        XCTAssertTrue(model.canInspectSeats)
        model.inspectSeat("south")
        XCTAssertEqual(model.displayProjection().viewer, "south")
        model.inspectSeat("unknown")
        XCTAssertEqual(model.selectedViewer, "south")
    }

    func testForcedLastCardClosingTheDealHasOnlyTheTrickConfirmation() throws {
        let model = try makeModel(viewerPolicy: .followsActor)
        driveToPlay(model)
        for _ in 0..<27 {
            guard case let .playing(play) = model.engine.state else { return XCTFail("Expected card play") }
            let card = try XCTUnwrap(model.engine.legalCards(for: play.currentPlayer).first)
            model.send(.playCard(player: play.currentPlayer, card: card))
            model.advance()
        }
        var cards: [CardPlay] = []
        for position in 1...3 {
            guard case let .playing(last) = model.engine.state else { return XCTFail("Expected last trick") }
            XCTAssertEqual(model.selectedViewer, last.currentPlayer)
            let turn = try XCTUnwrap(ForcedCardTurn(model.projection()))
            XCTAssertTrue(turn.isFinalTrick)
            XCTAssertNil(turn.acknowledgementHold)
            cards.append(turn.play)
            model.sendForcedCard(turn)
            XCTAssertNil(model.lastError)
            XCTAssertEqual(model.displayProjection().currentTrick, cards)
            XCTAssertEqual(model.requiresAdvanceTap, position == 3)
            if position < 3 { XCTAssertNil(model.pendingAdvance) }
        }
        guard case let .dealFinished(result) = model.engine.state else { return XCTFail("Expected a complete deal") }
        XCTAssertEqual(model.pendingAdvance?.finalTrickWinner, try XCTUnwrap(result.completedTricks.last).winner)
        model.advance()
        XCTAssertNil(model.pendingAdvance)
        guard case .dealFinished = model.displayProjection().phase else { return XCTFail("Expected scores") }
    }

    func testTrickCloseFreezesTheFeltOnAllFourPlays() throws {
        let model = try makeModel()
        driveToPlay(model)

        model.send(.playCard(player: "north", card: Card(.spades, .ace)))
        model.send(.playCard(player: "east", card: Card(.spades, .seven)))
        model.send(.playCard(player: "south", card: Card(.clubs, .seven)))

        let pending = try XCTUnwrap(model.pendingAdvance, "trick close should freeze the felt")
        XCTAssertEqual(pending.trickPlays?.count, 3,
                       "three-player trick close stores all three plays")
        XCTAssertEqual(pending.trickWinner, "north",
                       "frozen view names the trick winner so counts can be rolled back")
    }

    func testDisplayProjectionRollsBackTrickCountWhileFrozen() throws {
        let model = try makeModel()
        driveToPlay(model)

        model.send(.playCard(player: "north", card: Card(.spades, .ace)))
        model.send(.playCard(player: "east", card: Card(.spades, .seven)))
        model.send(.playCard(player: "south", card: Card(.clubs, .seven)))

        let display = model.displayProjection()
        XCTAssertEqual(display.currentTrick.count, 3,
                       "frozen trick should still show three cards on the felt")
        XCTAssertEqual(display.trickCounts["north"], 0,
                       "winner's count is rolled back to its pre-close value while frozen")
        let liveProjection = model.projection()
        XCTAssertEqual(liveProjection.trickCounts["north"], 1,
                       "live projection still reflects the engine's true post-clear state")
    }

    func testFourPlayerRaspasyFreezeDoesNotRevealSecondTalonLeadEarly() throws {
        let players: [PlayerID] = ["north", "east", "south", "west"]
        let model = try GameViewModel(
            players: players,
            rules: .sochi,
            firstDealer: "north",
            viewerPolicy: .pinned("north"),
            dealSource: ScriptedDealSource(decks: [Deck.standard32])
        )
        model.startDeal()
        for player in ["east", "south", "west"] as [PlayerID] {
            model.send(.bid(player: player, call: .pass))
        }

        let opening = model.projection(revealAll: false)
        let firstLead = try XCTUnwrap(opening.talon.first?.knownCard)
        XCTAssertEqual(opening.talon, [.known(firstLead), .hidden])

        while case let .playing(playing) = model.engine.state,
              playing.completedTricks.isEmpty {
            let actor = playing.currentPlayer
            let card = try XCTUnwrap(model.engine.legalCards(for: actor).min())
            model.send(.playCard(player: actor, card: card))
        }

        let pending = try XCTUnwrap(model.pendingAdvance)
        XCTAssertEqual(pending.trickPlays?.count, 4,
                       "the dealer-owned talon lead is part of the visible trick")
        XCTAssertEqual(pending.talonOverride, [.known(firstLead), .hidden])
        XCTAssertEqual(model.projection(revealAll: false).talon.compactMap(\.knownCard).count, 2,
                       "the live engine has advanced to the second opening lead")
        XCTAssertEqual(model.displayProjection(revealAll: false).talon, [.known(firstLead), .hidden],
                       "the frozen table must not reveal that second lead before acknowledgement")
    }

    func testSharedTrickPresentationPreservesExactOpenPhaseAndPublicTalon() throws {
        var preProjection = try makeModel().projection(revealAll: false)
        let openPhase = ProjectedPhase.playing(
            currentPlayer: "south",
            leader: "north",
            kind: .game(
                declarer: "north",
                contract: GameContract(6, .suit(.spades)),
                defenders: ["east", "south"],
                whisters: ["east"],
                defenderPlayMode: .open
            )
        )
        let visibleTalon: [ProjectedCard] = [.known(Card(.hearts, .ace)), .hidden]
        preProjection.phase = openPhase
        preProjection.completedTrickCount = 9
        preProjection.talon = visibleTalon

        let trick = Trick(
            leader: "west",
            leadSuit: .hearts,
            talonLead: CardPlay(player: "west", card: Card(.hearts, .ace)),
            plays: [
                CardPlay(player: "north", card: Card(.hearts, .king)),
                CardPlay(player: "east", card: Card(.hearts, .queen)),
                CardPlay(player: "south", card: Card(.hearts, .jack)),
            ],
            winner: "west"
        )

        let hold = try XCTUnwrap(AdvancePresentation.completedTrickHold(
            events: [.trickCompleted(trick)],
            viewer: "east",
            preProjection: preProjection,
            visibleTalonBeforeAction: visibleTalon
        ))

        XCTAssertEqual(hold.phaseOverride, openPhase)
        XCTAssertEqual(hold.completedTrickCountOverride, 9)
        XCTAssertEqual(hold.finalTrickWinner, "west")
        XCTAssertEqual(hold.talonOverride, visibleTalon)
        XCTAssertEqual(hold.trickPlays, trick.tablePlays)
    }

    func testAdvanceReleasesTheFreeze() throws {
        let model = try makeModel()
        driveToPlay(model)

        model.send(.playCard(player: "north", card: Card(.spades, .ace)))
        model.send(.playCard(player: "east", card: Card(.spades, .seven)))
        model.send(.playCard(player: "south", card: Card(.clubs, .seven)))
        XCTAssertNotNil(model.pendingAdvance)

        model.advance()

        XCTAssertNil(model.pendingAdvance, "advance() drops the freeze")
        XCTAssertFalse(model.idleHintActive, "advance() resets the idle escalation flag")
        XCTAssertEqual(model.displayProjection().currentTrick, [],
                       "post-advance display matches the live engine state")
    }

    func testGateIsBypassedWhenDisabled() throws {
        let model = try makeModel()
        model.tapToAdvanceEnabled = false
        driveToPlay(model)

        model.send(.playCard(player: "north", card: Card(.spades, .ace)))
        model.send(.playCard(player: "east", card: Card(.spades, .seven)))
        model.send(.playCard(player: "south", card: Card(.clubs, .seven)))

        XCTAssertNil(model.pendingAdvance,
                     "with the gate off the engine cascades exactly as it always did")
    }

    func testBotStrategicActionAppendsAPlayerFacingInsight() async throws {
        let model = try makeModel()
        let profile = BotProfile(difficulty: .expert, temperament: .careful)
        model.botStrategies["east"] = HeuristicStrategy(
            profile: profile,
            planner: CardPlayPlanner(samples: 1)
        )
        model.botMoveDelay = .zero
        model.tapToAdvanceEnabled = false

        model.startDeal()
        model.send(.bid(player: "north", call: .pass))

        for _ in 0..<40 where model.botInsights.isEmpty {
            await Task.yield()
        }

        let insight = try XCTUnwrap(model.botInsights.last)
        XCTAssertEqual(insight.actor, "east")
        XCTAssertEqual(insight.profile, profile)
        XCTAssertEqual(insight.rationale.category, .auction)
    }

    func testIdleHintFiresImmediatelyWhenDelayIsZero() throws {
        let model = try makeModel()
        // A zero delay flips `idleHintActive` synchronously inside
        // `startIdleHintTimer`, which lets the test assert the
        // escalation behaviour without sleeping or polling.
        model.idleHintDelay = .zero
        driveToPlay(model)

        model.send(.playCard(player: "north", card: Card(.spades, .ace)))
        model.send(.playCard(player: "east", card: Card(.spades, .seven)))
        model.send(.playCard(player: "south", card: Card(.clubs, .seven)))

        XCTAssertNotNil(model.pendingAdvance)
        XCTAssertTrue(model.idleHintActive,
                      "with a zero idle delay the prominent hint should already be up")
    }

    func testIdleHintFiresAfterDelayElapsesOnTestClock() async throws {
        // Verifies the time-driven escalation that the zero-delay shortcut
        // above can't actually exercise. With a `TestClock` we can advance
        // virtual time deterministically and observe the published flag flip.
        let testClock = TestClock()
        let model = try withDependencies {
            $0.continuousClock = testClock
        } operation: {
            let model = try makeModel()
            model.idleHintDelay = .seconds(4)
            driveToPlay(model)

            model.send(.playCard(player: "north", card: Card(.spades, .ace)))
            model.send(.playCard(player: "east", card: Card(.spades, .seven)))
            model.send(.playCard(player: "south", card: Card(.clubs, .seven)))
            return model
        }

        XCTAssertNotNil(model.pendingAdvance, "trick close should freeze the felt")
        XCTAssertFalse(model.idleHintActive,
                       "the prominent hint should not fire before the delay elapses")

        await testClock.advance(by: .seconds(4))
        // Yield once so the hint task's continuation runs to completion.
        await Task.yield()

        XCTAssertTrue(model.idleHintActive,
                      "after the delay elapses on the test clock the hint should be up")
    }

    func testFreezeSuppressesPlayableCardsForViewer() throws {
        let model = try makeModel()
        // Pinned to north so the viewer is also the trick winner once the
        // trick closes. Without the suppression in displayProjection the
        // viewer could tap a card and skip the freeze.
        driveToPlay(model)

        model.send(.playCard(player: "north", card: Card(.spades, .ace)))
        model.send(.playCard(player: "east", card: Card(.spades, .seven)))
        model.send(.playCard(player: "south", card: Card(.clubs, .seven)))

        let display = model.displayProjection()
        XCTAssertTrue(display.legal.playableCards.isEmpty,
                      "frozen view never offers playable cards — first tap acknowledges the beat")
    }

    func testViewerSelfPlayDoesNotFireGateEvenWithBotsBehind() throws {
        let model = try makeModel()
        model.botStrategies["east"] = InertStrategy()
        model.botStrategies["south"] = InertStrategy()
        // Park the bot move delay so the bot scheduler can't race the
        // assertion if the gate-skip path schedules a follow-up move.
        model.botMoveDelay = .seconds(60)
        driveToPlay(model)

        model.send(.playCard(player: "north", card: Card(.spades, .ace)))

        XCTAssertNil(model.pendingAdvance,
                     "viewer's own card play never freezes — they just chose it")
    }

    func testBotCardPlayDoesNotFreezeFeltMidTrickWhenAnotherBotIsNext() throws {
        let model = try makeModel()
        model.botStrategies["east"] = InertStrategy()
        model.botStrategies["south"] = InertStrategy()
        model.botMoveDelay = .seconds(60)
        driveToPlay(model)

        // North leads, East (bot) replies. South (also bot) is up next,
        // but the gate should wait for the completed trick instead of
        // asking the user to acknowledge every bot card.
        model.send(.playCard(player: "north", card: Card(.spades, .ace)))
        XCTAssertNil(model.pendingAdvance, "viewer self-play sanity check")
        model.send(.playCard(player: "east", card: Card(.spades, .seven)))

        XCTAssertNil(model.pendingAdvance,
                     "mid-trick bot cards should advance on bot pacing; the completed trick is the tap point")
    }

    func testBotClosingCardFreezesCompletedTrick() throws {
        let model = try makeModel()
        model.botStrategies["east"] = InertStrategy()
        model.botStrategies["south"] = InertStrategy()
        model.botMoveDelay = .seconds(60)
        driveToPlay(model)

        model.send(.playCard(player: "north", card: Card(.spades, .ace)))
        model.send(.playCard(player: "east", card: Card(.spades, .seven)))
        XCTAssertNil(model.pendingAdvance)
        model.send(.playCard(player: "south", card: Card(.clubs, .seven)))

        let pending = try XCTUnwrap(model.pendingAdvance,
                                    "the final card of the trick should freeze the completed trick")
        XCTAssertEqual(pending.trickPlays?.count, 3)
        XCTAssertEqual(model.displayProjection().currentTrick.count, 3)
    }

    func testBotCardPlayDoesNotFreezeWhenViewerIsNext() throws {
        let model = try makeModel(viewerPolicy: .pinned("south"))
        // Pin the viewer to south so after east (bot) plays second, the
        // viewer is the next actor — the gate must stay quiet because
        // the viewer's own play will be the advance.
        model.botStrategies["east"] = InertStrategy()
        model.botMoveDelay = .seconds(60)
        driveToPlay(model)

        // North (declarer) leads. East (bot) follows. Viewer (south) is next.
        model.send(.playCard(player: "north", card: Card(.spades, .ace)))
        model.send(.playCard(player: "east", card: Card(.spades, .seven)))

        XCTAssertNil(model.pendingAdvance,
                     "no freeze when the viewer is up next — their own tap is the advance")
    }

    func testPrikupRevealFreezesForDefenderViewer() throws {
        let model = try makeModel()
        // Pinned viewer is north (default in makeModel). Drive an
        // auction where east wins so north is a defender — the prikup
        // reveal should freeze on the viewer.
        model.botStrategies["east"] = InertStrategy()
        model.botStrategies["south"] = InertStrategy()
        model.botMoveDelay = .seconds(60)
        model.startDeal()
        model.send(.bid(player: "north", call: .pass))
        model.send(.bid(player: "east", call: .bid(Self.sixSpades)))
        model.send(.bid(player: "south", call: .pass))

        let pending = try XCTUnwrap(model.pendingAdvance,
                                    "prikup reveal should freeze for defender viewers")
        XCTAssertEqual(pending.waitingOn, "north")
        XCTAssertNil(pending.trickPlays, "prikup gate has no trick override")
    }

    func testPrikupRevealDoesNotFreezeForDeclarerViewer() throws {
        let model = try makeModel()
        // Default viewer (north) wins the auction in driveToPlay's first
        // three sends. The declarer is the viewer, so no prikup gate.
        model.startDeal()
        model.send(.bid(player: "north", call: .bid(Self.sixSpades)))
        model.send(.bid(player: "east", call: .pass))
        model.send(.bid(player: "south", call: .pass))

        XCTAssertNil(model.pendingAdvance,
                     "the declarer is about to discard interactively — no extra acknowledgement tap")
    }

    func testLocalSettlementWaitsForEachHumanBeforeScoring() throws {
        let model = try makeModel()
        driveToMiserePlay(model)

        let settlement = try XCTUnwrap(model.engine.legalSettlements(for: "north").first)

        model.send(.proposeSettlement(player: "north", settlement: settlement))

        XCTAssertNil(model.lastError)
        guard case let .playing(pending) = model.engine.state else {
            return XCTFail("an offer must not imply another human's acceptance")
        }
        XCTAssertEqual(pending.pendingSettlement?.acceptedBy, ["north"])
        model.send(.acceptSettlement(player: "east"))
        guard case let .playing(oneAccepted) = model.engine.state else {
            return XCTFail("south must still have a chance to respond")
        }
        XCTAssertEqual(oneAccepted.pendingSettlement?.acceptedBy, ["north", "east"])
        model.send(.acceptSettlement(player: "south"))
        guard case let .dealFinished(result) = model.engine.state else {
            return XCTFail("expected the local agreement to score the deal")
        }
        XCTAssertEqual(result.settlement, settlement)
        XCTAssertTrue(result.completedTricks.isEmpty,
                      "an agreement settles the unplayed tricks rather than fabricating them")
    }

    func testLocalSettlementDoesNotForceBotPartyConsent() throws {
        let model = try makeModel()
        driveToMiserePlay(model)
        // east becomes a bot party; the long delay parks its async decision so
        // the synchronous proposal flow can be inspected on its own.
        model.botMoveDelay = .seconds(60)
        model.botStrategies["east"] = HeuristicStrategy()

        let settlement = try XCTUnwrap(model.engine.legalSettlements(for: "north").first)
        model.send(.proposeSettlement(player: "north", settlement: settlement))

        guard case let .playing(playing) = model.engine.state else {
            return XCTFail("a bot party hasn't agreed, so the deal must not settle")
        }
        let proposal = try XCTUnwrap(playing.pendingSettlement)
        XCTAssertEqual(proposal.acceptedBy, ["north"],
                       "both the bot and the other human must respond for themselves")
        XCTAssertFalse(proposal.acceptedBy.contains("east"),
                       "a human must not be able to force a settlement past a bot party")
    }
}

/// No-op strategy so test seats can be marked as bots without the
/// bot scheduler interfering with the manually-driven action sequence.
private struct InertStrategy: PlayerStrategy {
    func decide(snapshot: PreferansSnapshot, viewer: PlayerID) async -> PreferansAction? {
        nil
    }
}
