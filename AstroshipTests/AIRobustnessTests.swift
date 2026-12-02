//  AIRobustnessTests.swift
//
//  SOFT-011 (an invalid AI move throws and changes nothing), SOFT-012 (the AI never uses hidden information),
//  SOFT-010 (determinism), SOFT-024 (the AI never fires at revealed cells).

import XCTest
@testable import Astroship_Apple_Apps

final class AIRobustnessTests: XCTestCase {

    private func twoCellShip() -> ShipAsset { var s = ShipAsset(); s.length = 2; return s }

    private func battle(opponentShipAt cells: [GridPoint]) throws -> GameState {
        var game = GameState()
        try game.placeShip(twoCellShip(), at: [GridPoint(x: 0, y: 9, z: 0), GridPoint(x: 1, y: 9, z: 0)])
        try game.placeShip(twoCellShip(), at: cells, forOpponent: true)
        try game.beginBattle()
        return game
    }

    /// Fires a run of misses at the opponent, with throwaway replies from the other side.
    private func fireMisses(_ game: inout GameState, at points: [GridPoint]) throws {
        var reply = 0
        for point in points {
            _ = try game.fire(at: point)
            _ = try game.fire(at: GridPoint(x: reply % 14, y: 8, z: 3), atOpponent: false)
            reply += 1
        }
    }

    // MARK: - No trap when no cell is left

    func testAIsDoNotTrapWhenTheBoardHasNoUnknownCells() throws {
        // Force a grid with no fog and no unhit ship: every cell revealed (e.g. by radar, SOFT-024).
        var game = try battle(opponentShipAt: [GridPoint(x: 5, y: 0), GridPoint(x: 6, y: 0)])
        game.opponentGrid = [[[CellState]]](
            repeating: [[CellState]](repeating: [CellState](repeating: .radar, count: GRID_CONSTANTS.WIDTH),
                                     count: GRID_CONSTANTS.HEIGHT),
            count: GRID_CONSTANTS.DEPTH
        )
        for ai in [DumbScanAI() as any GameAI, CrissCrossAI()] {
            var random = SeededGenerator(seed: 1)
            let shot = ai.nextShot(on: game, firingAt: .opponent, using: &random)
            XCTAssertFalse(shot.isInBounds)
            // SOFT-011: GameState rejects it and changes nothing.
            var copy = game
            XCTAssertThrowsError(try copy.fire(at: shot))
            XCTAssertEqual(copy, game)
        }
    }

    // MARK: - SOFT-012: hidden information

    func testShotsDoNotDependOnWhereUnhitShipsAreHidden() throws {
        // Two games with the SAME shot history and DIFFERENT hidden fleets. The AI may only use revealed
        // results, so with the same seed it must choose the same next shot.
        let misses = (0 ..< 6).map { GridPoint(x: $0, y: 0, z: 0) }
        var a = try battle(opponentShipAt: [GridPoint(x: 10, y: 5, z: 2), GridPoint(x: 11, y: 5, z: 2)])
        var b = try battle(opponentShipAt: [GridPoint(x: 2, y: 7, z: 1), GridPoint(x: 2, y: 8, z: 1)])
        try fireMisses(&a, at: misses)
        try fireMisses(&b, at: misses)
        // What the player can see (an unhit ship looks like fog) must be identical, while the hidden fleets differ.
        func visible(_ g: GameState) -> [[[CellState]]] { g.opponentGrid.map { $0.map { $0.map(\.asSeenOnEnemyGrid) } } }
        XCTAssertEqual(visible(a), visible(b), "setup: the visible results must match")
        XCTAssertNotEqual(a.opponentGrid, b.opponentGrid, "setup: the hidden fleets must differ")

        for ai in [DumbScanAI() as any GameAI, CrissCrossAI()] {
            for seed in UInt64(1) ... UInt64(25) {
                var ra = SeededGenerator(seed: seed)
                var rb = SeededGenerator(seed: seed)
                XCTAssertEqual(ai.nextShot(on: a, firingAt: .opponent, using: &ra),
                               ai.nextShot(on: b, firingAt: .opponent, using: &rb),
                               "\(ai.name) seed \(seed) leaked the hidden fleet")
            }
        }
    }

    func testAIsNeverFireAtResolvedCells() throws {
        var random = SeededGenerator(seed: 77)
        var game = GameState()
        try AIFleet.placeStraightFleet(on: &game, forOpponent: false, using: &random)
        try AIFleet.placeStraightFleet(on: &game, forOpponent: true, using: &random)
        try game.beginBattle()
        var cursor = 0
        for ai in [DumbScanAI() as any GameAI, CrissCrossAI()] {
            var local = game
            while !local.isGameOver {
                let shooterIsMe = local.currentTurn == .me
                let shot = ai.nextShot(on: local, firingAt: shooterIsMe ? .opponent : .me, using: &random)
                let grid = shooterIsMe ? local.opponentGrid : local.myGrid
                XCTAssertTrue([.fog, .ship].contains(grid[shot.z][shot.y][shot.x]), "\(ai.name) fired at a resolved cell \(shot)")
                _ = try local.fire(at: shot, atOpponent: shooterIsMe)
                cursor += 1
                if cursor > 5000 { return XCTFail("runaway game") }
            }
        }
    }

    // MARK: - SOFT-010: determinism through a whole match

    func testWholeMatchReplaysShotForShot() throws {
        func playout(seed: UInt64) throws -> [GridPoint] {
            var random = SeededGenerator(seed: seed)
            var game = GameState()
            try AIFleet.placeStraightFleet(on: &game, forOpponent: false, using: &random)
            try AIFleet.placeStraightFleet(on: &game, forOpponent: true, using: &random)
            try game.beginBattle()
            var shots: [GridPoint] = []
            while !game.isGameOver {
                let mine = game.currentTurn == .me
                let shot = CrissCrossAI().nextShot(on: game, firingAt: mine ? .opponent : .me, using: &random)
                _ = try game.fire(at: shot, atOpponent: mine)
                shots.append(shot)
            }
            return shots
        }
        XCTAssertEqual(try playout(seed: 2026), try playout(seed: 2026))
        XCTAssertNotEqual(try playout(seed: 2026), try playout(seed: 2027))
    }
}
