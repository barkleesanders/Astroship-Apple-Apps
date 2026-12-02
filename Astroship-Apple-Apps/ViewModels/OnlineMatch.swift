//  OnlineMatch.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  One online match over the existing Game Center transport (SOFT-003, INTE-012), using the hidden-information
//  protocol of DECISIONS D-02. It knows nothing about GameKit: it is given a `send` closure and is fed every
//  decoded message through `receive`, so two OnlineMatch objects can be wired together in a test.
//
//    1. each side places a fleet and sends `commit(SHA-256(fleet + nonce))` before the first shot,
//    2. when both commitments are in, the side with the smaller player id fires first (the same rule on both devices),
//    3. a shot goes out as `shot`; only the OWNER of the grid answers, with `shotResult`,
//    4. when a fleet is sunk the loser sends `reveal`, the winner checks it against the commitment and every answer,
//       then sends its own `reveal` for the loser to check.
//  Anything a peer sends out of turn, twice, out of bounds or contradicting its own commitment ends the match.

import Combine
import Foundation

/** How an online match ended, and whether the other player's answers were proven honest.
*/
nonisolated enum OnlineResult: Equatable {
    // All of the loser's ships sank and both placements checked out against their commitments.
    case verified(winner: Side)
    // The match ended by surrender; nothing is left to verify.
    case surrendered(winner: Side)
    // A reveal failed verification (or the peer broke the protocol): the match is void.
    case cheatingDetected(String)
    // The connection dropped before the match finished.
    case disconnected
}

/** OnlineMatch is one online match over the Game Center transport, using the commitment protocol of D-02. It knows nothing about GameKit. */
@MainActor
final class OnlineMatch: ObservableObject {
    enum Stage: Equatable {
        // Ships are being placed on this device.
        case placing
        // My commitment is sent; waiting for the opponent's.
        case awaitingOpponentCommitment
        // Shots are being exchanged.
        case battle
        // A fleet sank. Both sides now reveal and verify.
        case revealing
        case finished(OnlineResult)
    }

    @Published private(set) var game: GameState
    @Published private(set) var stage: Stage = .placing
    @Published private(set) var lastEvent = "Place your fleet."

    let localPlayerID: String
    let opponentPlayerID: String

    private let send: (AstroshipMessage) throws -> Void
    private var nonce = ""
    private var myCommitment = ""
    private var peerCommitment: String?
    // The shot I fired and am waiting for an answer to. Only one at a time.
    private var pendingShot: GridPoint?
    // Every answer the opponent gave to my shots, in order (to verify its fleet at the end).
    private var answersFromOpponent: [PlacementCommitment.AnsweredShot] = []
    // Every answer I gave to the opponent's shots, in order (to check its reveal of my side is complete).
    private var answersIGave: [PlacementCommitment.AnsweredShot] = []
    private var sentReveal = false
    private var receivedReveal = false
    private var peerLost = false
    private var iLost = false

    // - Parameters:
    //   - send: puts one message on the wire (the Game Center transport in the app, a stub in a test).
    //   - nonce: the secret behind my commitment; random by default.
    init(localPlayerID: String,
         opponentPlayerID: String,
         playableDepth: Int = GRID_CONSTANTS.DEPTH,
         nonce: String? = nil,
         send: @escaping (AstroshipMessage) throws -> Void) {
        self.localPlayerID = localPlayerID
        self.opponentPlayerID = opponentPlayerID
        self.send = send
        self.game = GameState(playableDepth: playableDepth)
        var generator = SystemRandomNumberGenerator()
        self.nonce = nonce ?? PlacementCommitment.makeNonce(using: &generator)
    }

    // True when this device fires first. Both devices compute the same answer, so no message is needed.
    var iGoFirst: Bool { localPlayerID < opponentPlayerID }

    // MARK: - Placement and commitment

    /// Locks in my fleet and sends the commitment. The fleet is validated by GameState, so a bad plan changes nothing.
    func commit(fleet plans: [PlacedShipPlan]) {
        guard stage == .placing else { return }
        var placed = GameState(playableDepth: game.playableDepth)
        do {
            for plan in plans { try placed.placeShip(plan.asset, at: plan.cells) }
            guard placed.myShips.map(\.asset.length).sorted() == FleetSpec.lengths.sorted() else {
                lastEvent = "A fleet is exactly \(FleetSpec.lengths.count) ships."
                return
            }
        } catch {
            lastEvent = error.localizedDescription
            return
        }
        game = placed
        myCommitment = PlacementCommitment.commitment(of: PlacementCommitment.reveal(of: placed.myShips), nonce: nonce)
        do {
            try send(.commit(myCommitment))
        } catch {
            lastEvent = "Could not send your fleet commitment: \(error.localizedDescription)"
            return
        }
        stage = .awaitingOpponentCommitment
        lastEvent = "Fleet locked in. Waiting for your opponent."
        startBattleIfReady()
    }

    private func startBattleIfReady() {
        guard stage == .awaitingOpponentCommitment, peerCommitment != nil else { return }
        do {
            try game.beginOnlineBattle(firstTurn: iGoFirst ? .me : .opponent)
            stage = .battle
            lastEvent = iGoFirst ? "Battle started. Your shot." : "Battle started. Your opponent fires first."
        } catch {
            fail("Could not start the battle: \(error.localizedDescription)")
        }
    }

    // MARK: - Firing

    /// Fires at the opponent's grid. Nothing is sent unless the shot is legal right now.
    func fire(at point: GridPoint) {
        guard stage == .battle, game.currentTurn == .me, pendingShot == nil else { return }
        guard point.isPlayable(depth: game.playableDepth),
              game.opponentGrid[point.z][point.y][point.x] == .fog else {
            lastEvent = "That cell cannot be fired at."
            return
        }
        do {
            try send(.shot(x: point.x, y: point.y, z: point.z))
            pendingShot = point
            lastEvent = "You fired at \(CellState.spoken(point).lowercased()). Waiting for the answer."
        } catch {
            lastEvent = "Could not send your shot: \(error.localizedDescription)"
        }
    }

    /// Gives up. The match ends at once for both sides, with nothing to verify.
    func surrender() {
        guard stage == .battle || stage == .awaitingOpponentCommitment else { return }
        try? send(.surrender)
        stage = .finished(.surrendered(winner: .opponent))
        lastEvent = "You surrendered."
    }

    /// The connection dropped (Game Center reported the peer gone).
    func peerDisconnected() {
        if case .finished = stage { return }
        stage = .finished(.disconnected)
        lastEvent = "Your opponent disconnected."
    }

    // MARK: - Receiving

    /// Handles one decoded message from the opponent. Never trusts it: anything illegal for the current stage ends
    /// the match as a protocol violation instead of changing the game.
    func receive(_ message: AstroshipMessage) {
        if case .finished = stage { return }
        switch message {
        case .ping:
            break
        case let .commit(hash):
            guard peerCommitment == nil else { return fail("The opponent sent a second commitment.") }
            peerCommitment = hash
            startBattleIfReady()
        case let .shot(x, y, z):
            receiveShot(GridPoint(x: x, y: y, z: z))
        case let .shotResult(x, y, z, outcome, defeated):
            receiveResult(GridPoint(x: x, y: y, z: z), outcome: outcome, defeated: defeated)
        case let .reveal(ships, revealedNonce):
            receiveReveal(ships: ships, nonce: revealedNonce)
        case .surrender:
            stage = .finished(.surrendered(winner: .me))
            lastEvent = "Your opponent surrendered. You win."
        }
    }

    private func receiveShot(_ point: GridPoint) {
        guard stage == .battle, game.currentTurn == .opponent else {
            return fail("The opponent fired out of turn.")
        }
        do {
            let result = try game.fire(at: point, atOpponent: false)
            let outcome: ShotOutcome
            switch result {
            case .miss: outcome = .miss
            case .hit: outcome = .hit
            case .sunk: outcome = .sunk
            }
            let defeated = game.isGameOver
            answersIGave.append(.init(point: point, outcome: outcome, defeated: defeated))
            try send(.shotResult(x: point.x, y: point.y, z: point.z, outcome: outcome, defeated: defeated))
            lastEvent = "Opponent fired at \(CellState.spoken(point).lowercased()): \(outcome == .sunk ? "hit, and the ship is sunk" : outcome.rawValue)."
            if defeated {
                iLost = true
                stage = .revealing
                lastEvent = "All your ships are sunk. You lose. Checking the match."
                try sendReveal()
            }
        } catch let error as GameStateError {
            fail("The opponent sent an illegal shot: \(error.localizedDescription)")
        } catch {
            lastEvent = "Could not answer the shot: \(error.localizedDescription)"
        }
    }

    private func receiveResult(_ point: GridPoint, outcome: ShotOutcome, defeated: Bool) {
        guard stage == .battle, let pending = pendingShot, pending == point else {
            return fail("The opponent answered a shot that was never fired.")
        }
        // A fleet has seven ships: "defeated" is only believable when the seventh ship has just been sunk.
        let sunkBefore = answersFromOpponent.filter { $0.outcome == .sunk }.count
        let sunkAfter = sunkBefore + (outcome == .sunk ? 1 : 0)
        guard defeated == (sunkAfter == GRID_CONSTANTS.MAX_NUMBER_OF_SHIPS) else {
            return fail("The opponent claimed a defeat that its own answers do not add up to.")
        }
        do {
            try game.recordMyShot(at: point, outcome: outcome, defeated: defeated)
        } catch {
            return fail("The opponent's answer could not be applied: \(error.localizedDescription)")
        }
        pendingShot = nil
        answersFromOpponent.append(.init(point: point, outcome: outcome, defeated: defeated))
        lastEvent = "You fired at \(CellState.spoken(point).lowercased()): \(outcome == .sunk ? "hit, and the ship is sunk" : outcome.rawValue)."
        if defeated {
            peerLost = true
            stage = .revealing
            lastEvent = "You win! Every enemy ship is sunk. Checking the match."
        }
    }

    // MARK: - Reveal and verification

    private func sendReveal() throws {
        guard !sentReveal else { return }
        sentReveal = true
        try send(.reveal(ships: PlacementCommitment.reveal(of: game.myShips), nonce: nonce))
        finishIfBothRevealed()
    }

    private func receiveReveal(ships: [ShipReveal], nonce revealedNonce: String) {
        guard stage == .revealing, !receivedReveal else {
            return fail("The opponent revealed its fleet at the wrong time.")
        }
        guard let committed = peerCommitment else { return fail("The opponent revealed a fleet it never committed to.") }
        receivedReveal = true
        if let violation = PlacementCommitment.verify(ships: ships,
                                                       nonce: revealedNonce,
                                                       against: committed,
                                                       answers: answersFromOpponent,
                                                       playableDepth: game.playableDepth) {
            return fail(violation.localizedDescription)
        }
        // The winner's reveal came first or second: either way, answer with mine so the other side can check me.
        do {
            try sendReveal()
        } catch {
            return fail("Could not send the reveal: \(error.localizedDescription)")
        }
        finishIfBothRevealed()
    }

    private func finishIfBothRevealed() {
        guard sentReveal, receivedReveal else { return }
        let winner: Side = peerLost ? .me : .opponent
        stage = .finished(.verified(winner: winner))
        lastEvent = winner == .me
            ? "You win! The match was checked and every answer was honest."
            : "You lose. The match was checked and every answer was honest."
    }

    private func fail(_ reason: String) {
        stage = .finished(.cheatingDetected(reason))
        lastEvent = "The match was stopped: \(reason)"
    }
}
