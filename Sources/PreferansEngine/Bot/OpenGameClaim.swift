import Foundation

extension PreferansEngine {
    /// Only settle by total when the two defensive hands score as one side.
    /// Compare the final declarer total, not the composer's arbitrary split
    /// of the remaining defensive tricks between the two seats.
    func canSettleOpenGame(_ play: PlayingState, knownTo viewer: PlayerID) -> Bool {
        guard case let .game(game) = play.kind, game.defenderPlayMode == .open,
              game.whisters.count == 1, rules.singleWhistScoring != .ownHandOnly,
              play.currentTrick.isEmpty, play.activePlayers.count == 3,
              let offer = play.pendingSettlement, offer.settlement.target == game.declarer,
              play.settlementParties.contains(viewer),
              let seat = play.activePlayers.firstIndex(of: game.declarer),
              let lead = play.activePlayers.firstIndex(of: play.currentPlayer)
        else { return false }

        let remaining = 10 - play.completedTricks.count
        let needed = offer.settlement.targetTricks - (play.trickCounts[game.declarer] ?? 0)
        guard (0...remaining).contains(needed) else { return false }
        let left = play.activePlayers[(seat + 1) % 3]
        let right = play.activePlayers[(seat + 2) % 3]
        guard let a = play.hands[left], let b = play.hands[right] else { return false }
        var proof = TrickProof(trump: play.kind.trumpSuit, leader: (lead + 3 - seat) % 3,
                               left: a, right: b)
        if viewer == game.declarer {
            // Both opponents are face up. A declarer offering N must be able
            // to take N. A declarer receiving N will not give up a better line.
            guard let hand = play.hands[viewer] else { return false }
            if offer.proposer == viewer {
                return proof.canWin(needed, with: hand) == true
            }
            return proof.canWin(needed + 1, with: hand) == false
        }

        // A defending bot cannot look at the real hand or discard. Prove the
        // claim for every allocation consistent with play, or keep playing.
        guard offer.proposer == game.declarer, remaining > 1 else { return false }
        var unseen = Set(Deck.standard32)
        unseen.subtract(a)
        unseen.subtract(b)
        unseen.subtract(play.completedTricks.flatMap(\.plays).map(\.card))
        let cards = unseen.sorted()
        guard cards.count == remaining + 2 else { return false }
        var found = false
        for i in cards.indices {
            for j in cards.indices where j > i {
                var candidate = play
                candidate.discard = [cards[i], cards[j]]
                let hand = cards.filter { !candidate.discard.contains($0) }
                candidate.hands[game.declarer] = hand
                do { try Self.validateInvariants(.playing(candidate)) }
                catch { continue }
                guard proof.canWin(needed, with: hand) == true else { return false }
                found = true
            }
        }
        return found
    }
}

/// Bounded minimax for an open contract. Seat zero is the declarer; the
/// other two seats cooperate. A bit per card, eight consecutive bits per suit.
private struct TrickProof {
    private struct Position: Hashable {
        var declarer: UInt32
        var left: UInt32
        var right: UInt32
        var leader: Int
        var needed: Int
    }

    private let trump: Suit?
    private let leader: Int
    private let left: UInt32
    private let right: UInt32
    private var cache: [Position: Bool] = [:]
    private var budget = 120_000
    private enum Limit: Error { case exhausted }

    init(trump: Suit?, leader: Int, left: [Card], right: [Card]) {
        self.trump = trump
        self.leader = leader
        self.left = Self.mask(left)
        self.right = Self.mask(right)
    }

    private static func mask(_ hand: [Card]) -> UInt32 {
        hand.reduce(0) { $0 | (1 << ($1.suit.rawValue * 8 + $1.rank.rawValue - 7)) }
    }

    private func suitMask(_ suit: Suit) -> UInt32 { 0xff << (8 * suit.rawValue) }

    /// Unknown is not a win for either side. Share the search budget across
    /// all possible discards, and memoize only completed proofs.
    mutating func canWin(_ needed: Int, with hand: [Card]) -> Bool? {
        let declarer = Self.mask(hand)
        // On lead, cashing winners is independent of every possible discard
        // by the defenders. Side suits are safe only if nobody can ruff.
        if leader == 0 {
            let defense = left | right
            let canRuff = trump.map { defense & suitMask($0) != 0 } ?? false
            var winners = 0
            for suit in Suit.allCases where !canRuff || suit == trump {
                let opposing = defense & suitMask(suit)
                let higher = (declarer & suitMask(suit)) >> (32 - opposing.leadingZeroBitCount)
                winners += higher.nonzeroBitCount
            }
            if winners >= needed { return true }
        }
        return try? search(Position(declarer: declarer, left: left, right: right,
                                    leader: leader, needed: needed))
    }

    private mutating func search(_ p: Position) throws -> Bool {
        if p.needed <= 0 { return true }
        if p.needed > p.declarer.nonzeroBitCount { return false }
        if let result = cache[p] { return result }
        let result = try move(p, depth: 0, lead: nil, best: nil, winner: p.leader, played: 0)
        cache[p] = result
        return result
    }

    private mutating func move(_ p: Position, depth: Int, lead: Suit?, best: Card?,
                               winner: Int, played: UInt32) throws -> Bool {
        guard budget > 0, !Task.isCancelled else { throw Limit.exhausted }
        budget -= 1
        let seat = (p.leader + depth) % 3
        let hand = seat == 0 ? p.declarer : (seat == 1 ? p.left : p.right)
        var choices = hand
        if let lead {
            let follow = hand & suitMask(lead)
            let trumps = trump.map { hand & suitMask($0) } ?? 0
            if follow != 0 { choices = follow }
            else if trumps != 0 { choices = trumps }
        }
        // Ranks in an uninterrupted run held by one player are equivalent.
        // Keep cards already played to this trick in the comparison.
        let live = p.declarer | p.left | p.right | played
        while choices != 0 {
            let index = 31 - choices.leadingZeroBitCount
            let bit = UInt32(1) << index
            let card = Deck.standard32[index]
            choices ^= bit
            var lower = live & suitMask(card.suit) & (bit - 1)
            while lower != 0 {
                let next = UInt32(1) << (31 - lower.leadingZeroBitCount)
                guard choices & next != 0 else { break }
                choices ^= next
                lower ^= next
            }
            var child = p
            switch seat {
            case 0: child.declarer ^= bit
            case 1: child.left ^= bit
            default: child.right ^= bit
            }
            let suit = lead ?? card.suit
            let beats = best.map { PreferansEngine.compare(card, $0, leadSuit: suit, trump: trump) == .orderedDescending } ?? true
            let winningSeat = beats ? seat : winner
            let result: Bool
            if depth == 2 {
                child.leader = winningSeat
                if winningSeat == 0 { child.needed -= 1 }
                result = try search(child)
            } else {
                result = try move(child, depth: depth + 1, lead: suit, best: beats ? card : best,
                                  winner: winningSeat, played: played | bit)
            }
            if result == (seat == 0) { return result }
        }
        return seat != 0
    }
}
