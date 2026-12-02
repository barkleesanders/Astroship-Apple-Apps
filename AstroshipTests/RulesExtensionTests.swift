//  RulesExtensionTests.swift
//
//  SOFT-023 (2D-only mode: depth fixed at 0), the online additions to GameState, ELEC-010 (a match can be saved
//  and resumed exactly), and SOFT-006 (the PRD's nextShot(on:rng:) shape).

import XCTest
@testable import Astroship_Apple_Apps

final class RulesExtensionTests: XCTestCase {

    // MARK: - SOFT-023

    func testTwoDGameRefusesShipsAndShotsOnOtherLayers() throws {
        var game = GameState(playableDepth: GRID_CONSTANTS.ONLY_2D_DEPTH)
        var ship = ShipAsset()
        ship.length = 2
        XCTAssertThrowsError(try game.placeShip(ship, at: [GridPoint(x: 0, y: 0, z: 1), GridPoint(x: 1, y: 0, z: 1)]))
        XCTAssertNoThrow(try game.placeShip(ship, at: [GridPoint(x: 0, y: 0), GridPoint(x: 1, y: 0)]))
        try game.placeShip(ship, at: [GridPoint(x: 0, y: 5), GridPoint(x: 1, y: 5)], forOpponent: true)
        try game.beginBattle()
        XCTAssertThrowsError(try game.fire(at: GridPoint(x: 0, y: 0, z: 1))) {
            XCTAssertEqual($0 as? GameStateError, .outOfBounds(GridPoint(x: 0, y: 0, z: 1)))
        }
    }

    func testTwoDAIsOnlyEverShootOnLayerZeroAndStillWin() throws {
        for ai in [DumbScanAI() as any GameAI, CrissCrossAI(), AiCareyAI(heatmap: HistoryHeatmap(records: [])), AiBlazeAI(heatmap: HistoryHeatmap(records: []))] {
            var random = SeededGenerator(seed: 9)
            var game = GameState(playableDepth: 1)
            try AIFleet.placeFleet(on: &game, forOpponent: false, using: &random)
            try AIFleet.placeFleet(on: &game, forOpponent: true, using: &random)
            try game.beginBattle()
            var shots = 0
            while !game.isGameOver {
                let mine = game.currentTurn == .me
                let shot = ai.nextShot(on: game, firingAt: mine ? .opponent : .me, using: &random)
                XCTAssertEqual(shot.z, 0, "\(ai.name) left layer 0")
                _ = try game.fire(at: shot, atOpponent: mine)
                shots += 1
                XCTAssertLessThan(shots, GRID_CONSTANTS.WIDTH * GRID_CONSTANTS.HEIGHT * 2 + 1)
            }
        }
    }

    @MainActor
    func testTwoDSoloMatchIsPlayedOnOneLayer() async {
        let match = SoloMatch(settings: SoloSettings(only2D: true), seed: 4, thinkDelay: .zero)
        match.shuffleFleets()
        XCTAssertEqual(match.game.playableDepth, 1)
        XCTAssertTrue((match.game.myShips + match.game.opponentShips).allSatisfy { $0.cells.allSatisfy { $0.z == 0 } })
        match.startBattle()
        match.playerFire(at: GridPoint(x: 0, y: 0, z: 2))
        XCTAssertEqual(match.playerShots, 0, "a shot on another layer must change nothing")
    }

    func testSettingsSummaryAndDepthForTwoD() {
        let settings = SoloSettings(skillLevel: 4, only2D: true)
        XCTAssertEqual(settings.playableDepth, 1)
        XCTAssertTrue(settings.setupSummary.hasSuffix("2D only"))
        XCTAssertEqual(SoloSettings().playableDepth, GRID_CONSTANTS.DEPTH)
    }

    // MARK: - SOFT-006

    func testPRDShapedNextShotAdapterFiresAtTheHumanGrid() throws {
        var random = SeededGenerator(seed: 1)
        var game = GameState()
        try AIFleet.placeFleet(on: &game, forOpponent: false, using: &random)
        try AIFleet.placeFleet(on: &game, forOpponent: true, using: &random)
        try game.beginBattle()
        for ai in [DumbScanAI() as any GameAI, CrissCrossAI()] {
            var a = SeededGenerator(seed: 3), b = SeededGenerator(seed: 3)
            XCTAssertEqual(ai.nextShot(on: game, rng: &a), ai.nextShot(on: game, firingAt: .me, using: &b))
        }
    }

    // MARK: - Online GameState additions

    func testOnlineBattleNeedsAFleetAndRecordsMyShots() throws {
        var game = GameState()
        XCTAssertThrowsError(try game.beginOnlineBattle(firstTurn: .me)) { XCTAssertEqual($0 as? GameStateError, .noShipsPlaced) }
        var ship = ShipAsset(); ship.length = 2
        try game.placeShip(ship, at: [GridPoint(x: 0, y: 0), GridPoint(x: 1, y: 0)])
        try game.beginOnlineBattle(firstTurn: .opponent)
        XCTAssertThrowsError(try game.recordMyShot(at: GridPoint(x: 3, y: 3), outcome: .miss, defeated: false)) {
            XCTAssertEqual($0 as? GameStateError, .notYourTurn)
        }
        _ = try game.fire(at: GridPoint(x: 5, y: 5), atOpponent: false)
        try game.recordMyShot(at: GridPoint(x: 3, y: 3), outcome: .hit, defeated: false)
        XCTAssertEqual(game.opponentGrid[0][3][3], .hit)
        XCTAssertEqual(game.currentTurn, .opponent)
        _ = try game.fire(at: GridPoint(x: 6, y: 5), atOpponent: false)
        XCTAssertThrowsError(try game.recordMyShot(at: GridPoint(x: 3, y: 3), outcome: .miss, defeated: false)) {
            XCTAssertEqual($0 as? GameStateError, .alreadyFired(GridPoint(x: 3, y: 3)))
        }
        XCTAssertThrowsError(try game.recordMyShot(at: GridPoint(x: 14, y: 3), outcome: .miss, defeated: false))
    }

    // MARK: - ELEC-010: GameState and the dice survive a round trip

    func testGameStateAndGeneratorRoundTripThroughJSON() throws {
        var random = SeededGenerator(seed: 33)
        var game = GameState(playableDepth: 1)
        try AIFleet.placeFleet(on: &game, forOpponent: false, using: &random)
        try AIFleet.placeFleet(on: &game, forOpponent: true, using: &random)
        try game.beginBattle()
        _ = try game.fire(at: GridPoint(x: 2, y: 2))
        let data = try JSONEncoder().encode(SoloMatchSnapshot(settings: SoloSettings(only2D: true), game: game, random: random, playerShots: 1))
        let back = try JSONDecoder().decode(SoloMatchSnapshot.self, from: data)
        XCTAssertEqual(back.game, game)
        var original = random, restored = back.random
        XCTAssertEqual((0 ..< 5).map { _ in original.next() }, (0 ..< 5).map { _ in restored.next() })
    }
}
