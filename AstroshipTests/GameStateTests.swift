//  GameStateTests.swift
//
//  Tests for the pure rules in Core/GameState.swift: placement validation (SOFT-011, SOFT-013),
//  firing, sinking, turn order and win detection. Part of the SYSA-001 test reports.

import XCTest
@testable import Astroship_Apple_Apps

final class GameStateTests: XCTestCase {

    private func ship(length: Int) -> ShipAsset {
        var asset = ShipAsset()
        asset.length = length
        return asset
    }

    private func line(length: Int, x: Int = 0, y: Int = 0, z: Int = 0) -> [GridPoint] {
        (0 ..< length).map { GridPoint(x: x + $0, y: y, z: z) }
    }

    /// A tiny battle: me = one 2-cell ship, opponent = one 2-cell ship.
    private func smallBattle() throws -> GameState {
        var game = GameState()
        try game.placeShip(ship(length: 2), at: line(length: 2, y: 5))
        try game.placeShip(ship(length: 2), at: line(length: 2, y: 0), forOpponent: true)
        try game.beginBattle()
        return game
    }

    // MARK: - Placement validation

    func testShipLengthOutsideTwoToFiveIsRejected() {
        for length in [-1, 0, 1, 6, 9] {
            var game = GameState()
            let cells = length > 0 ? line(length: length) : []
            XCTAssertThrowsError(try game.placeShip(ship(length: length), at: cells), "length \(length) was accepted") { error in
                XCTAssertEqual(error as? GameStateError, .invalidShipLength(length))
            }
            XCTAssertTrue(game.myShips.isEmpty, "a rejected ship must change nothing")
        }
    }

    func testZeroLengthShipCannotMakeTheGameUnwinnable() throws {
        // Before the fix a length-0 ship was accepted; it has no cells, so it could never sink and the
        // opponent's fleet could never be fully sunk.
        var game = GameState()
        XCTAssertThrowsError(try game.placeShip(ship(length: 0), at: [], forOpponent: true))
        try game.placeShip(ship(length: 2), at: line(length: 2, y: 5))
        try game.placeShip(ship(length: 2), at: line(length: 2, y: 0), forOpponent: true)
        try game.beginBattle()
        _ = try game.fire(at: GridPoint(x: 0, y: 0))
        _ = try game.fire(at: GridPoint(x: 9, y: 9), atOpponent: false)
        _ = try game.fire(at: GridPoint(x: 1, y: 0))
        XCTAssertEqual(game.winner, .me)
    }

    func testDisconnectedShipIsRejected() {
        var game = GameState()
        let apart = [GridPoint(x: 0, y: 0, z: 0), GridPoint(x: 5, y: 0, z: 0)]
        XCTAssertThrowsError(try game.placeShip(ship(length: 2), at: apart)) { error in
            XCTAssertEqual(error as? GameStateError, .disconnectedShip)
        }
        // A diagonal touch is not a face touch.
        let diagonal = [GridPoint(x: 0, y: 0, z: 0), GridPoint(x: 1, y: 1, z: 0)]
        XCTAssertThrowsError(try game.placeShip(ship(length: 2), at: diagonal)) { error in
            XCTAssertEqual(error as? GameStateError, .disconnectedShip)
        }
    }

    func testBentAndDepthShapesAreAccepted() throws {
        var game = GameState()
        // A T: three across, two down from the middle.
        let tShape = [GridPoint(x: 3, y: 0), GridPoint(x: 4, y: 0), GridPoint(x: 5, y: 0),
                      GridPoint(x: 4, y: 1), GridPoint(x: 4, y: 2)]
        try game.placeShip(ship(length: 5), at: tShape)
        // A ship that runs into the screen.
        try game.placeShip(ship(length: 4), at: (0 ..< 4).map { GridPoint(x: 10, y: 5, z: $0) })
        XCTAssertEqual(game.myShips.count, 2)
    }

    func testOutOfBoundsOverlapAndWrongCountAreRejected() throws {
        var game = GameState()
        XCTAssertThrowsError(try game.placeShip(ship(length: 2), at: [GridPoint(x: 13, y: 0), GridPoint(x: 14, y: 0)])) {
            XCTAssertEqual($0 as? GameStateError, .outOfBounds(GridPoint(x: 14, y: 0)))
        }
        XCTAssertThrowsError(try game.placeShip(ship(length: 3), at: line(length: 2))) {
            XCTAssertEqual($0 as? GameStateError, .wrongLength(expected: 3, actual: 2))
        }
        try game.placeShip(ship(length: 2), at: line(length: 2))
        XCTAssertThrowsError(try game.placeShip(ship(length: 2), at: line(length: 2, x: 1))) {
            XCTAssertEqual($0 as? GameStateError, .overlappingShip(GridPoint(x: 1, y: 0)))
        }
        XCTAssertThrowsError(try game.placeShip(ship(length: 2), at: [GridPoint(x: 0, y: 3), GridPoint(x: 0, y: 3)])) {
            // a repeated cell is both an overlap and disconnected-free; it must be rejected either way
            XCTAssertNotNil($0 as? GameStateError)
        }
    }

    func testSevenShipCap() throws {
        var game = GameState()
        for row in 0 ..< GRID_CONSTANTS.MAX_NUMBER_OF_SHIPS {
            try game.placeShip(ship(length: 2), at: line(length: 2, y: row))
        }
        XCTAssertThrowsError(try game.placeShip(ship(length: 2), at: line(length: 2, y: 8))) {
            XCTAssertEqual($0 as? GameStateError, .tooManyShips)
        }
    }

    func testBattleNeedsShipsOnBothSides() throws {
        var game = GameState()
        XCTAssertThrowsError(try game.beginBattle()) { XCTAssertEqual($0 as? GameStateError, .noShipsPlaced) }
        try game.placeShip(ship(length: 2), at: line(length: 2))
        XCTAssertThrowsError(try game.beginBattle()) { XCTAssertEqual($0 as? GameStateError, .noShipsPlaced) }
    }

    func testCannotPlaceAfterBattleStarts() throws {
        var game = try smallBattle()
        XCTAssertThrowsError(try game.placeShip(ship(length: 2), at: line(length: 2, y: 8))) {
            XCTAssertEqual($0 as? GameStateError, .notInPlacement)
        }
    }

    // MARK: - Firing

    func testShotsOnlyInBattleAndOnTurn() throws {
        var placing = GameState()
        XCTAssertThrowsError(try placing.fire(at: GridPoint(x: 0, y: 0))) { XCTAssertEqual($0 as? GameStateError, .notInBattle) }

        var game = try smallBattle()
        // It is my turn, so the opponent may not fire.
        XCTAssertThrowsError(try game.fire(at: GridPoint(x: 0, y: 0), atOpponent: false)) {
            XCTAssertEqual($0 as? GameStateError, .notYourTurn)
        }
    }

    func testInvalidShotsChangeNothing() throws {
        var game = try smallBattle()
        let before = game
        XCTAssertThrowsError(try game.fire(at: GridPoint(x: 14, y: 0))) // x out of bounds
        XCTAssertThrowsError(try game.fire(at: GridPoint(x: 0, y: 10)))
        XCTAssertThrowsError(try game.fire(at: GridPoint(x: 0, y: 0, z: 4)))
        XCTAssertThrowsError(try game.fire(at: GridPoint(x: -1, y: -1, z: -1)))
        XCTAssertEqual(game, before)
    }

    func testHitMissSunkAndTurnHandover() throws {
        var game = try smallBattle()
        XCTAssertEqual(try game.fire(at: GridPoint(x: 5, y: 5)), .miss)
        XCTAssertEqual(game.currentTurn, .opponent)
        _ = try game.fire(at: GridPoint(x: 9, y: 9), atOpponent: false)
        XCTAssertEqual(try game.fire(at: GridPoint(x: 0, y: 0)), .hit)
        _ = try game.fire(at: GridPoint(x: 9, y: 8), atOpponent: false)
        guard case .sunk = try game.fire(at: GridPoint(x: 1, y: 0)) else {
            return XCTFail("second cell of a 2-cell ship should sink it")
        }
        XCTAssertEqual(game.winner, .me)
        XCTAssertThrowsError(try game.fire(at: GridPoint(x: 2, y: 0))) { XCTAssertEqual($0 as? GameStateError, .notInBattle) }
    }

    func testFiringTwiceAtTheSameCellIsRejected() throws {
        var game = try smallBattle()
        _ = try game.fire(at: GridPoint(x: 5, y: 5))
        _ = try game.fire(at: GridPoint(x: 9, y: 9), atOpponent: false)
        XCTAssertThrowsError(try game.fire(at: GridPoint(x: 5, y: 5))) {
            XCTAssertEqual($0 as? GameStateError, .alreadyFired(GridPoint(x: 5, y: 5)))
        }
    }

    func testOpponentCanWin() throws {
        var game = try smallBattle()
        _ = try game.fire(at: GridPoint(x: 9, y: 9))
        _ = try game.fire(at: GridPoint(x: 0, y: 5), atOpponent: false)
        _ = try game.fire(at: GridPoint(x: 9, y: 8))
        _ = try game.fire(at: GridPoint(x: 1, y: 5), atOpponent: false)
        XCTAssertEqual(game.winner, .opponent)
    }

    func testGameStateSurvivesCodableRoundTrip() throws {
        var game = try smallBattle()
        _ = try game.fire(at: GridPoint(x: 0, y: 0))
        let data = try JSONEncoder().encode(game)
        XCTAssertEqual(try JSONDecoder().decode(GameState.self, from: data), game)
    }
}
