//  SoloMatchTests.swift
//
//  SOFT-002 (a solo game can be played), SOFT-011 (AI shots are validated like human shots),
//  SOFT-015 (the AI fires exactly once per turn, only on its turn, and chooses its shot off the main thread),
//  SOFT-021 (a finished match yields one MatchRecord), SOFT-020 (full solo games, win and loss).

import XCTest
@testable import Astroship_Apple_Apps

/// Records which thread the AI chose its shot on, and how often it was asked.
private final class ThreadSpy: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0
    private var onMain = 0
    func note() {
        lock.lock(); defer { lock.unlock() }
        calls += 1
        if Thread.isMainThread { onMain += 1 }
    }
    var snapshot: (calls: Int, onMain: Int) { lock.lock(); defer { lock.unlock() }; return (calls, onMain) }
}

private struct SpyAI: GameAI {
    let name = "Spy"
    let spy: ThreadSpy
    func nextShot(on game: GameState, firingAt side: Side, using random: inout SeededGenerator) -> GridPoint {
        spy.note()
        return CrissCrossAI().nextShot(on: game, firingAt: side, using: &random)
    }
}

@MainActor
final class SoloMatchTests: XCTestCase {

    private func shotsFired(on grid: [[[CellState]]]) -> Int {
        grid.joined().joined().filter { $0 == .hit || $0 == .miss }.count
    }

    private func firstFogCell(on grid: [[[CellState]]]) -> GridPoint? {
        for z in 0 ..< GRID_CONSTANTS.DEPTH {
            for y in 0 ..< GRID_CONSTANTS.HEIGHT {
                for x in 0 ..< GRID_CONSTANTS.WIDTH {
                    let cell = grid[z][y][x]
                    if cell == .fog || cell == .ship { return GridPoint(x: x, y: y, z: z) }
                }
            }
        }
        return nil
    }

    private func readyMatch(seed: UInt64 = 1, ai: (any GameAI)? = nil, thinkDelay: Duration = .zero,
                            onFinished: @escaping (MatchRecord) -> Void = { _ in }) -> SoloMatch {
        let match = SoloMatch(settings: SoloSettings(), ai: ai, seed: seed, thinkDelay: thinkDelay, onFinished: onFinished)
        match.shuffleFleets()
        match.startBattle()
        return match
    }

    func testShuffleFleetsPlacesSevenShipsEachAndStartBattleBegins() {
        let match = SoloMatch(seed: 3, thinkDelay: .zero)
        match.shuffleFleets()
        XCTAssertEqual(match.game.myShips.count, GRID_CONSTANTS.MAX_NUMBER_OF_SHIPS)
        XCTAssertEqual(match.game.opponentShips.count, GRID_CONSTANTS.MAX_NUMBER_OF_SHIPS)
        XCTAssertEqual(match.game.phase, .placement)
        match.startBattle()
        XCTAssertEqual(match.game.phase, .battle)
    }

    func testTheAIFiresExactlyOncePerPlayerShot() async throws {
        let match = readyMatch(seed: 11)
        for round in 1 ... 5 {
            let target = try XCTUnwrap(firstFogCell(on: match.game.opponentGrid))
            match.playerFire(at: target)
            await match.waitForAITurn()
            XCTAssertEqual(shotsFired(on: match.game.opponentGrid), round, "player shots after round \(round)")
            XCTAssertEqual(shotsFired(on: match.game.myGrid), round, "the AI must fire exactly once per player shot")
            XCTAssertEqual(match.game.currentTurn, .me)
            XCTAssertFalse(match.isAIThinking)
        }
    }

    func testTheAIChoosesItsShotOffTheMainThread() async throws {
        let spy = ThreadSpy()
        let match = readyMatch(seed: 5, ai: SpyAI(spy: spy))
        for _ in 0 ..< 4 {
            match.playerFire(at: try XCTUnwrap(firstFogCell(on: match.game.opponentGrid)))
            await match.waitForAITurn()
        }
        let seen = spy.snapshot
        XCTAssertEqual(seen.calls, 4)
        XCTAssertEqual(seen.onMain, 0, "AI shot selection ran on the main thread")
    }

    func testAPlayerShotWhileTheAIIsThinkingIsIgnored() async throws {
        let match = readyMatch(seed: 8, thinkDelay: .milliseconds(150))
        match.playerFire(at: try XCTUnwrap(firstFogCell(on: match.game.opponentGrid)))
        XCTAssertTrue(match.isAIThinking)
        let second = GridPoint(x: 13, y: 9, z: 3)
        match.playerFire(at: second)
        await match.waitForAITurn()
        XCTAssertEqual(shotsFired(on: match.game.opponentGrid), 1, "the second shot came out of turn")
        XCTAssertEqual(match.playerShots, 1)
    }

    func testAStaleAITurnCannotTouchTheNewMatch() async throws {
        let match = readyMatch(seed: 9, thinkDelay: .milliseconds(150))
        match.playerFire(at: try XCTUnwrap(firstFogCell(on: match.game.opponentGrid)))
        match.shuffleFleets() // reset while the AI is thinking
        await match.waitForAITurn()
        XCTAssertEqual(match.game.phase, .placement)
        XCTAssertEqual(shotsFired(on: match.game.myGrid), 0, "an AI shot from the old match landed on the new one")
        XCTAssertFalse(match.isAIThinking)
    }

    func testPlayerCannotFireBeforeTheBattleStarts() {
        let match = SoloMatch(seed: 2, thinkDelay: .zero)
        match.shuffleFleets()
        match.playerFire(at: GridPoint(x: 0, y: 0))
        XCTAssertEqual(match.playerShots, 0)
        XCTAssertEqual(shotsFired(on: match.game.opponentGrid), 0)
    }

    func testFullMatchesEndWithExactlyOneRecord() async throws {
        for seed in UInt64(1) ... UInt64(6) {
            var records: [MatchRecord] = []
            let match = readyMatch(seed: seed, onFinished: { records.append($0) })
            var guardCount = 0
            while !match.game.isGameOver, guardCount < 600 {
                guard let target = firstFogCell(on: match.game.opponentGrid) else { break }
                match.playerFire(at: target)
                await match.waitForAITurn()
                guardCount += 1
            }
            XCTAssertTrue(match.game.isGameOver, "seed \(seed) never finished")
            XCTAssertEqual(records.count, 1, "seed \(seed): onFinished must fire exactly once")
            let record = try XCTUnwrap(records.first)
            XCTAssertEqual(record.strategy, "CrissCross")
            XCTAssertEqual(record.skillLevel, 5)
            XCTAssertEqual(record.shotCount, match.playerShots)
            XCTAssertEqual(record.outcome, match.game.winner == .me ? .win : .loss)
            XCTAssertEqual(match.finishedRecord, record)
        }
    }

    /// Plays a whole match with `player` choosing the human's shots. Returns the finished record.
    private func playMatch(seed: UInt64, player: any GameAI) async throws -> MatchRecord {
        let match = readyMatch(seed: seed)
        var playerRandom = SeededGenerator(seed: seed &+ 1000)
        while !match.game.isGameOver {
            match.playerFire(at: player.nextShot(on: match.game, firingAt: .opponent, using: &playerRandom))
            await match.waitForAITurn()
        }
        return try XCTUnwrap(match.finishedRecord)
    }

    func testWinAndLossBothReachableAndRecorded() async throws {
        // SOFT-020: full solo games, win and loss. A player firing blindly (DumbScan) loses to CrissCross,
        // a player hunting like CrissCross and moving first wins, so both outcomes must be reachable.
        var losses = 0
        var wins = 0
        for seed in UInt64(1) ... UInt64(8) {
            if try await playMatch(seed: seed, player: DumbScanAI()).outcome == .loss { losses += 1 }
            if try await playMatch(seed: seed, player: CrissCrossAI()).outcome == .win { wins += 1 }
        }
        XCTAssertGreaterThan(losses, 0, "no loss was ever recorded")
        XCTAssertGreaterThan(wins, 0, "no win was ever recorded")
    }
}
