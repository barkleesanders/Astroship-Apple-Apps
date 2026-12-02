//  OnlineMatchTests.swift
//
//  SOFT-003 / INTE-012: a whole online match between two OnlineMatch objects joined by an in-memory wire, using the
//  hidden-information protocol of D-02 (commitment, owner-answered shots, reveal and verification). Plus the
//  cheats the protocol must catch.

import XCTest
@testable import Astroship_Apple_Apps

/// Two queues standing in for the Game Center connection. Delivery is ordered, like a reliable GKMatch.
@MainActor
private final class Wire {
    var a: OnlineMatch!
    var b: OnlineMatch!
    private var toA: [AstroshipMessage] = []
    private var toB: [AstroshipMessage] = []
    /// Rewrites a message from B to A on the way (a cheating B). Return nil to drop it.
    var tamperFromB: ((AstroshipMessage) -> AstroshipMessage?)?
    var tamperFromA: ((AstroshipMessage) -> AstroshipMessage?)?
    var sentByA: [AstroshipMessage] = []
    var sentByB: [AstroshipMessage] = []

    init(depth: Int = GRID_CONSTANTS.DEPTH) {
        a = OnlineMatch(localPlayerID: "A-player", opponentPlayerID: "B-player", playableDepth: depth) { [unowned self] message in
            sentByA.append(message)
            if let out = tamperFromA?(message) ?? (tamperFromA == nil ? message : nil) { toB.append(out) }
        }
        b = OnlineMatch(localPlayerID: "B-player", opponentPlayerID: "A-player", playableDepth: depth) { [unowned self] message in
            sentByB.append(message)
            if let out = tamperFromB?(message) ?? (tamperFromB == nil ? message : nil) { toA.append(out) }
        }
    }

    /// Delivers everything until both queues are empty.
    func pump() {
        var guardCount = 0
        while !toA.isEmpty || !toB.isEmpty {
            while !toB.isEmpty { b.receive(toB.removeFirst()) }
            while !toA.isEmpty { a.receive(toA.removeFirst()) }
            guardCount += 1
            if guardCount > 5000 { XCTFail("wire loop"); return }
        }
    }

    func place(seedA: UInt64 = 1, seedB: UInt64 = 2, depth: Int = GRID_CONSTANTS.DEPTH) {
        var ra = SeededGenerator(seed: seedA), rb = SeededGenerator(seed: seedB)
        a.commit(fleet: PlacementModel.randomized(playableDepth: depth, using: &ra).plans)
        b.commit(fleet: PlacementModel.randomized(playableDepth: depth, using: &rb).plans)
        pump()
    }

    /// Plays turns with CrissCross on both sides until someone is done, or `maxTurns` is reached.
    func play(maxTurns: Int = 2000) {
        var random = SeededGenerator(seed: 77)
        var turns = 0
        while case .battle = a.stage, turns < maxTurns {
            let mover: OnlineMatch = a.game.currentTurn == .me ? a : b
            guard mover.game.currentTurn == .me else { break }
            let shot = CrissCrossAI().nextShot(on: mover.game, firingAt: .opponent, using: &random)
            mover.fire(at: shot)
            pump()
            turns += 1
        }
    }
}

@MainActor
final class OnlineMatchTests: XCTestCase {

    func testCommitmentsGoOutBeforeTheFirstShotAndTheSmallerIDFiresFirst() {
        let wire = Wire()
        wire.place()
        XCTAssertEqual(wire.a.stage, .battle)
        XCTAssertEqual(wire.b.stage, .battle)
        XCTAssertTrue(wire.a.iGoFirst)
        XCTAssertFalse(wire.b.iGoFirst)
        XCTAssertEqual(wire.a.game.currentTurn, .me)
        XCTAssertEqual(wire.b.game.currentTurn, .opponent)
        // Nothing but the commitments crossed the wire before the first shot, and each is a 64-char hash.
        for message in wire.sentByA + wire.sentByB {
            guard case let .commit(hash) = message else { return XCTFail("unexpected \(message)") }
            XCTAssertEqual(hash.count, 64)
        }
    }

    func testNoShotsBeforeBothCommitmentsAreIn() {
        let wire = Wire()
        var ra = SeededGenerator(seed: 1)
        wire.a.commit(fleet: PlacementModel.randomized(using: &ra).plans)
        wire.pump()
        XCTAssertEqual(wire.a.stage, .awaitingOpponentCommitment)
        wire.a.fire(at: GridPoint(x: 0, y: 0))
        XCTAssertEqual(wire.sentByA.count, 1, "only the commitment was sent")
    }

    func testWholeMatchIsPlayedAndVerifiedOnBothSides() {
        for (seedA, seedB) in [(UInt64(1), UInt64(2)), (3, 4), (5, 6)] {
            let wire = Wire()
            wire.place(seedA: seedA, seedB: seedB)
            wire.play()
            guard case let .finished(resultA) = wire.a.stage, case let .finished(resultB) = wire.b.stage else {
                return XCTFail("match did not finish: \(wire.a.stage) / \(wire.b.stage)")
            }
            guard case let .verified(winnerA) = resultA, case let .verified(winnerB) = resultB else {
                return XCTFail("not verified: \(resultA) / \(resultB)")
            }
            XCTAssertNotEqual(winnerA, winnerB, "A's win is B's loss")
            // The winner sank seven ships; the loser's fleet is fully sunk.
            let loser = winnerA == .me ? wire.b! : wire.a!
            XCTAssertTrue(loser.game.myShips.allSatisfy(\.isSunk))
        }
    }

    func testOnlyTheGridOwnerAnswersAndOnlyOneShotIsInFlight() {
        let wire = Wire()
        wire.place()
        wire.a.fire(at: GridPoint(x: 4, y: 4))
        wire.a.fire(at: GridPoint(x: 5, y: 5))   // second shot while one is unanswered: ignored
        XCTAssertEqual(wire.sentByA.filter { if case .shot = $0 { true } else { false } }.count, 1)
        wire.pump()
        let results = wire.sentByB.filter { if case .shotResult = $0 { true } else { false } }
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(wire.a.game.currentTurn, .opponent)
    }

    func testFiringOutOfTurnOrTwiceAtTheSameCellSendsNothing() {
        let wire = Wire()
        wire.place()
        wire.b.fire(at: GridPoint(x: 1, y: 1))        // B does not have the turn
        XCTAssertFalse(wire.sentByB.contains { if case .shot = $0 { true } else { false } })
        wire.a.fire(at: GridPoint(x: 1, y: 1)); wire.pump()
        wire.b.fire(at: GridPoint(x: 2, y: 2)); wire.pump()
        let before = wire.sentByA.count
        wire.a.fire(at: GridPoint(x: 1, y: 1))        // already shot
        XCTAssertEqual(wire.sentByA.count, before)
        wire.a.fire(at: GridPoint(x: 14, y: 1))       // off the board
        XCTAssertEqual(wire.sentByA.count, before)
    }

    // MARK: - Cheats

    func testAPeerShootingOutOfTurnEndsTheMatch() {
        let wire = Wire()
        wire.place()
        wire.a.receive(.shot(x: 0, y: 0, z: 0))   // it is A's turn to fire, not B's
        guard case .finished(.cheatingDetected) = wire.a.stage else { return XCTFail("\(wire.a.stage)") }
    }

    func testASecondCommitmentIsRefused() {
        let wire = Wire()
        wire.place()
        wire.a.receive(.commit(String(repeating: "a", count: 64)))
        guard case .finished(.cheatingDetected) = wire.a.stage else { return XCTFail("\(wire.a.stage)") }
    }

    func testAnAnswerToAShotThatWasNeverFiredIsRefused() {
        let wire = Wire()
        wire.place()
        wire.a.receive(.shotResult(x: 3, y: 3, z: 0, outcome: .hit, defeated: false))
        guard case .finished(.cheatingDetected) = wire.a.stage else { return XCTFail("\(wire.a.stage)") }
    }

    func testAPeerClaimingDefeatTooEarlyIsCaught() {
        let wire = Wire()
        wire.place()
        wire.a.fire(at: GridPoint(x: 0, y: 0))
        wire.a.receive(.shotResult(x: 0, y: 0, z: 0, outcome: .miss, defeated: true))
        guard case .finished(.cheatingDetected) = wire.a.stage else { return XCTFail("\(wire.a.stage)") }
    }

    /// B reports every hit as a miss. A cannot tell at the time, but B's reveal exposes it.
    func testLyingAboutAHitIsCaughtAtTheEnd() {
        let wire = Wire()
        wire.tamperFromB = { message in
            if case let .shotResult(x, y, z, outcome, defeated) = message, outcome == .hit {
                return .shotResult(x: x, y: y, z: z, outcome: .miss, defeated: defeated)
            }
            return message
        }
        wire.place()
        wire.play()
        guard case .finished(.cheatingDetected) = wire.a.stage else { return XCTFail("A saw \(wire.a.stage)") }
    }

    func testMovingAShipAfterCommittingIsCaughtByTheHash() {
        let wire = Wire()
        wire.tamperFromB = { message in
            // B reveals a different fleet than it committed to: shift every revealed ship's cells.
            if case let .reveal(ships, nonce) = message {
                var moved = ships
                moved[0].cells = moved[0].cells.map { GridPoint(x: ($0.x + 1) % GRID_CONSTANTS.WIDTH, y: $0.y, z: $0.z) }
                return .reveal(ships: moved, nonce: nonce)
            }
            return message
        }
        wire.place()
        wire.play()
        // B may be the winner or the loser; either way it must reveal, and A must catch the altered fleet.
        guard case .finished(.cheatingDetected) = wire.a.stage else { return XCTFail("A saw \(wire.a.stage)") }
    }

    func testRevealingWithTheWrongNonceFailsTheCommitment() {
        let ships = [ShipReveal(length: 2, shape: "I", cells: [GridPoint(x: 0, y: 0), GridPoint(x: 1, y: 0)])]
        let hash = PlacementCommitment.commitment(of: ships, nonce: String(repeating: "a", count: 32))
        XCTAssertEqual(PlacementCommitment.verify(ships: ships, nonce: String(repeating: "b", count: 32), against: hash, answers: []), .commitmentMismatch)
    }

    func testCommitmentIsIndependentOfShipOrder() {
        let one = ShipReveal(length: 2, shape: "I", cells: [GridPoint(x: 0, y: 0), GridPoint(x: 1, y: 0)])
        let two = ShipReveal(length: 3, shape: "I", cells: [GridPoint(x: 0, y: 2), GridPoint(x: 1, y: 2), GridPoint(x: 2, y: 2)])
        let nonce = String(repeating: "c", count: 32)
        XCTAssertEqual(PlacementCommitment.commitment(of: [one, two], nonce: nonce), PlacementCommitment.commitment(of: [two, one], nonce: nonce))
        XCTAssertNotEqual(PlacementCommitment.commitment(of: [one, two], nonce: nonce), PlacementCommitment.commitment(of: [one], nonce: nonce))
    }

    func testAnIllegalFleetCannotBeCommittedTo() {
        let wire = Wire()
        var ra = SeededGenerator(seed: 1)
        var plans = PlacementModel.randomized(using: &ra).plans
        plans.removeLast()   // six ships
        wire.a.commit(fleet: plans)
        XCTAssertEqual(wire.a.stage, .placing)
        XCTAssertTrue(wire.sentByA.isEmpty)
    }

    func testSurrenderAndDisconnectEndTheMatchWithNothingToVerify() {
        let wire = Wire()
        wire.place()
        wire.b.surrender()
        wire.pump()
        XCTAssertEqual(wire.a.stage, .finished(.surrendered(winner: .me)))
        XCTAssertEqual(wire.b.stage, .finished(.surrendered(winner: .opponent)))

        let other = Wire()
        other.place()
        other.a.peerDisconnected()
        XCTAssertEqual(other.a.stage, .finished(.disconnected))
    }

    func testTwoDOnlineMatchAlsoVerifies() {
        let wire = Wire(depth: 1)
        wire.place(depth: 1)
        wire.play()
        guard case .finished(.verified) = wire.a.stage else { return XCTFail("\(wire.a.stage)") }
    }

    // MARK: - Wire format v2

    func testVersionTwoMessagesRoundTripAndAreBoundsChecked() throws {
        let hash = String(repeating: "0", count: 64)
        let ships = [ShipReveal(length: 2, shape: "I", cells: [GridPoint(x: 0, y: 0), GridPoint(x: 1, y: 0)])]
        let messages: [AstroshipMessage] = [
            .commit(hash),
            .shotResult(x: 3, y: 2, z: 1, outcome: .sunk, defeated: false),
            .reveal(ships: ships, nonce: String(repeating: "f", count: 32)),
        ]
        for message in messages {
            XCTAssertEqual(try MoveCodec.decode(MoveCodec.encode(message)), message)
        }
        for bad: AstroshipMessage in [
            .commit("xyz"),
            .commit(String(repeating: "A", count: 64)),
            .shotResult(x: 14, y: 0, z: 0, outcome: .miss, defeated: false),
            .reveal(ships: ships, nonce: "zz"),
            .reveal(ships: [ShipReveal(length: 2, shape: "I", cells: [GridPoint(x: 99, y: 0)])], nonce: String(repeating: "f", count: 32)),
            .reveal(ships: Array(repeating: ships[0], count: 8), nonce: String(repeating: "f", count: 32)),
        ] {
            XCTAssertThrowsError(try MoveCodec.decode(MoveCodec.encode(bad)), "accepted \(bad.label)")
        }
    }

    func testVersionOneEnvelopeCannotCarryAVersionTwoKind() throws {
        let data = try JSONEncoder().encode(AstroshipEnvelope(version: 1, message: .commit(String(repeating: "0", count: 64))))
        XCTAssertThrowsError(try MoveCodec.decode(data))
        let ping = try JSONEncoder().encode(AstroshipEnvelope(version: 1, message: .ping))
        XCTAssertEqual(try MoveCodec.decode(ping), .ping)
    }
}
