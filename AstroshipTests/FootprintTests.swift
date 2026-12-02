//  FootprintTests.swift
//
//  SOFT-013: every ship is an I, X, T or Y footprint with exactly as many cells as its length (D-01),
//  placed by hand through PlacementModel or by the AI, inside the board, without overlap.

import XCTest
@testable import Astroship_Apple_Apps

final class FootprintTests: XCTestCase {

    func testWhichShapesExistAtWhichLength() {
        XCTAssertEqual(ShipShape.shapes(forLength: 2), [.I])
        XCTAssertEqual(ShipShape.shapes(forLength: 3), [.I])
        XCTAssertEqual(ShipShape.shapes(forLength: 4), [.I, .T])
        XCTAssertEqual(ShipShape.shapes(forLength: 5), [.I, .X, .T, .Y])
        XCTAssertEqual(ShipShape.shapes(forLength: 1), [])
        XCTAssertEqual(ShipShape.shapes(forLength: 6), [])
        XCTAssertEqual(ShipShape.X.canonicalCells(length: 4), [], "an X cannot be 4 cells long")
    }

    func testEveryFootprintHasExactlyLengthCellsAndIsConnected() {
        for length in SHIP_CONSTANTS.MIN_SHIP_LENGTH ... SHIP_CONSTANTS.MAX_SHIP_LENGTH {
            for shape in ShipShape.shapes(forLength: length) {
                for cells in ShipFootprint.orientations(of: shape, length: length) {
                    XCTAssertEqual(Set(cells).count, length, "\(shape) \(length)")
                    XCTAssertEqual(cells.map(\.x).min(), 0)
                    XCTAssertEqual(cells.map(\.y).min(), 0)
                    XCTAssertEqual(cells.map(\.z).min(), 0)
                    // Connected through face-touching neighbours.
                    var reached: Set<GridPoint> = [cells[0]]
                    var frontier = [cells[0]]
                    while let point = frontier.popLast() {
                        for next in neighbours(of: point) where cells.contains(next) && reached.insert(next).inserted {
                            frontier.append(next)
                        }
                    }
                    XCTAssertEqual(reached.count, length, "\(shape) \(length) is not one piece")
                }
            }
        }
    }

    /// Orientation counts follow from the symmetry of each shape: 2D (rotations and reflections in the plane)
    /// and 3D (the 48 signed axis permutations divided by the shape's symmetry group).
    func testOrientationCounts() {
        let expected2D: [(ShipShape, Int, Int)] = [(.I, 2, 2), (.I, 5, 2), (.T, 4, 4), (.T, 5, 4), (.X, 5, 1), (.Y, 5, 8)]
        for (shape, length, count) in expected2D {
            XCTAssertEqual(ShipFootprint.orientations(of: shape, length: length, only2D: true).count, count, "2D \(shape)\(length)")
        }
        let expected3D: [(ShipShape, Int, Int)] = [(.I, 2, 3), (.I, 5, 3), (.T, 4, 12), (.T, 5, 12), (.X, 5, 3), (.Y, 5, 24)]
        for (shape, length, count) in expected3D {
            XCTAssertEqual(ShipFootprint.orientations(of: shape, length: length).count, count, "3D \(shape)\(length)")
        }
    }

    func testFlatOrientationsComeFirst() {
        let all = ShipFootprint.orientations(of: .Y, length: 5)
        let flat = ShipFootprint.orientations(of: .Y, length: 5, only2D: true)
        XCTAssertEqual(Array(all.prefix(flat.count)), flat)
    }

    func testCellsOutsideTheBoardAreRefused() {
        XCTAssertNotNil(ShipFootprint.cells(shape: .I, length: 5, orientation: 0, anchor: GridPoint(x: 9, y: 0)))
        XCTAssertNil(ShipFootprint.cells(shape: .I, length: 5, orientation: 0, anchor: GridPoint(x: 10, y: 0)))
        XCTAssertNil(ShipFootprint.cells(shape: .I, length: 5, orientation: 99, anchor: GridPoint(x: 0, y: 0)))
        // 2D-only: layer 1 is not playable.
        XCTAssertNil(ShipFootprint.cells(shape: .I, length: 2, orientation: 0, anchor: GridPoint(x: 0, y: 0, z: 1), playableDepth: 1))
    }

    // MARK: - The AI places every footprint

    func testAIFleetUsesAllSevenShipsWithLegalFootprints() throws {
        var shapesSeen: Set<String> = []
        for seed in UInt64(1) ... UInt64(40) {
            var random = SeededGenerator(seed: seed)
            var game = GameState()
            try AIFleet.placeFleet(on: &game, forOpponent: false, using: &random)
            XCTAssertEqual(game.myShips.map(\.asset.length).sorted(), FleetSpec.lengths.sorted())
            for ship in game.myShips {
                XCTAssertEqual(ship.cells.count, ship.asset.length)
                shapesSeen.insert(ship.asset.shape)
                let shape = try XCTUnwrap(ShipShape(rawValue: ship.asset.shape))
                XCTAssertTrue(ShipShape.shapes(forLength: ship.asset.length).contains(shape))
            }
        }
        XCTAssertEqual(shapesSeen, ["I", "T", "X", "Y"], "across 40 fleets every footprint should appear")
    }

    func testTwoDimensionalFleetStaysInLayerZero() throws {
        for seed in UInt64(1) ... UInt64(20) {
            var random = SeededGenerator(seed: seed)
            var game = GameState(playableDepth: 1)
            try AIFleet.placeFleet(on: &game, forOpponent: false, using: &random)
            try AIFleet.placeFleet(on: &game, forOpponent: true, using: &random)
            XCTAssertTrue((game.myShips + game.opponentShips).allSatisfy { $0.cells.allSatisfy { $0.z == 0 } })
        }
    }

    // MARK: - Manual placement

    func testManualPlacementPlacesSevenShipsAndEnforcesTheRules() throws {
        var model = PlacementModel()
        XCTAssertEqual(model.currentLength, 2)
        XCTAssertEqual(model.shapes, [.I])
        try model.place(at: GridPoint(x: 0, y: 0))
        XCTAssertEqual(model.currentLength, 2)
        // Overlap is rejected and nothing changes.
        let before = model
        XCTAssertThrowsError(try model.place(at: GridPoint(x: 1, y: 0))) { XCTAssertEqual($0 as? GameStateError, .overlappingShip(GridPoint(x: 1, y: 0))) }
        XCTAssertEqual(model, before)
        // Off the board is rejected.
        XCTAssertThrowsError(try model.place(at: GridPoint(x: 13, y: 0)))
        for row in 1 ..< 6 {
            try model.place(at: GridPoint(x: 0, y: row))
        }
        XCTAssertEqual(model.plans.count, 6)
        XCTAssertFalse(model.isComplete)
        XCTAssertEqual(model.currentLength, 5)
        model.select(.X)
        XCTAssertEqual(model.shape, .X)
        try model.place(at: GridPoint(x: 5, y: 3))
        XCTAssertTrue(model.isComplete)
        XCTAssertNil(model.currentLength)
        XCTAssertEqual(model.plans.last?.asset.shape, "X")
        XCTAssertEqual(Set(model.plans.flatMap(\.cells)).count, FleetSpec.lengths.reduce(0, +), "no cell used twice")
    }

    func testSelectingAShapeThatDoesNotExistAtThatLengthIsIgnored() {
        var model = PlacementModel()
        model.select(.X)
        XCTAssertEqual(model.shape, .I)
    }

    func testRotateCyclesThroughEveryOrientationAndWraps() {
        var model = PlacementModel()
        let count = model.orientations.count
        XCTAssertEqual(count, 3)
        for _ in 0 ..< count { model.rotate() }
        XCTAssertEqual(model.orientationIndex, 0)
    }

    func testUndoTakesTheLastShipBackAndFreesItsCells() throws {
        var model = PlacementModel()
        try model.place(at: GridPoint(x: 0, y: 0))
        try model.place(at: GridPoint(x: 0, y: 1))
        XCTAssertTrue(model.undo())
        XCTAssertEqual(model.plans.count, 1)
        XCTAssertNoThrow(try model.place(at: GridPoint(x: 0, y: 1)), "the freed cells can be used again")
        var empty = PlacementModel()
        XCTAssertFalse(empty.undo())
    }

    func testTwoDOnlyPlacementOffersOnlyFlatOrientations() throws {
        let model = PlacementModel(playableDepth: 1)
        XCTAssertEqual(model.orientations.count, 2)
        XCTAssertNil(model.preview(at: GridPoint(x: 0, y: 0, z: 1)))
    }

    func testRandomizedFleetIsCompleteAndReproducible() {
        var a = SeededGenerator(seed: 5), b = SeededGenerator(seed: 5)
        let first = PlacementModel.randomized(using: &a)
        XCTAssertTrue(first.isComplete)
        XCTAssertEqual(first.plans, PlacementModel.randomized(using: &b).plans)
    }
}
