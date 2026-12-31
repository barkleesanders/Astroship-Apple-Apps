//  EmberShipSkinTests.swift
//
//  The Ember ship skin (ShipSkins/Ember sprites): rank maps smallest-to-largest onto
//  ember-ship-01...07, a hit ship wears the white-hot finish (08...14), a sunk ship
//  the grey finish (15...21), and every name matches a sprite in the asset catalog.

import XCTest
@testable import Astroship_Apple_Apps

final class EmberShipSkinTests: XCTestCase {

    private func ship(length: Int, hits: Int = 0) -> PlacedShip {
        var asset = ShipAsset()
        asset.length = length
        let cells = (0 ..< length).map { GridPoint(x: $0, y: 0, z: 0) }
        var placed = PlacedShip(asset: asset, cells: cells)
        placed.hits = Set(cells.prefix(hits))
        return placed
    }

    func testAssetNamesCoverAll21Sprites() {
        let names = EmberShipSkin.Finish.allCases.flatMap { finish in
            (0 ..< FleetSpec.lengths.count).map { EmberShipSkin.assetName(rank: $0, finish: finish) }
        }
        XCTAssertEqual(names.count, 21)
        XCTAssertEqual(Set(names).count, 21)
        XCTAssertEqual(names.first, "ember-ship-01")
        XCTAssertEqual(names.last, "ember-ship-21")
    }

    func testRankClampsToTheFleet() {
        XCTAssertEqual(EmberShipSkin.assetName(rank: -1, finish: .intact), "ember-ship-01")
        XCTAssertEqual(EmberShipSkin.assetName(rank: 99, finish: .sunk), "ember-ship-21")
    }

    func testFinishFollowsDamage() {
        XCTAssertEqual(EmberShipSkin.finish(for: ship(length: 3)), .intact)
        XCTAssertEqual(EmberShipSkin.finish(for: ship(length: 3, hits: 1)), .damaged)
        XCTAssertEqual(EmberShipSkin.finish(for: ship(length: 3, hits: 3)), .sunk)
    }

    func testRanksAreSmallestFirstAndStableForEqualLengths() {
        let fleet = FleetSpec.lengths.reversed().map { ship(length: $0) }
        let ranks = EmberShipSkin.ranks(of: fleet)
        XCTAssertEqual(Set(ranks), Set(0 ..< FleetSpec.lengths.count))
        // The length-5 ship (first in this reversed fleet) is the largest sprite.
        XCTAssertEqual(ranks[0], FleetSpec.lengths.count - 1)
        // Equal lengths keep fleet order, so no two ships share a sprite.
        let lengths = fleet.map(\.asset.length)
        for rank in 0 ..< ranks.count - 1 {
            let smaller = lengths[ranks.firstIndex(of: rank)!]
            let larger = lengths[ranks.firstIndex(of: rank + 1)!]
            XCTAssertLessThanOrEqual(smaller, larger)
        }
    }

    private func ship(shape: ShipShape, length: Int, orientation: [GridPoint]) -> PlacedShip {
        var asset = ShipAsset()
        asset.length = length
        asset.shape = shape.rawValue
        return PlacedShip(asset: asset, cells: orientation)
    }

    func testStraightShipsAreCoveredByTheirSprite() {
        let straight = ship(length: 4)
        XCTAssertEqual(EmberShipSkin.coveredCells(of: [straight], layer: 0), Set(straight.cells))
        XCTAssertEqual(EmberShipSkin.coveredCells(of: [straight], layer: 1), [], "no cells on that layer")
        XCTAssertEqual(EmberShipSkin.coveredCells(of: [], layer: 0), [], "no ships: every outline stays")
    }

    func testBranchingShipsKeepTheirOutlines() {
        var checked = 0
        for length in Set(FleetSpec.lengths) {
            for shape in ShipShape.shapes(forLength: length) where shape != .I {
                for cells in ShipFootprint.orientations(of: shape, length: length, only2D: true) {
                    let branching = ship(shape: shape, length: length, orientation: cells)
                    XCTAssertEqual(EmberShipSkin.coveredCells(of: [branching], layer: 0), [],
                                   "\(shape) of length \(length) has cells no sprite covers")
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 0, "no branching footprint was checked")
    }
}
