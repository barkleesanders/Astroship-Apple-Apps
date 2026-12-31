//  BoardLayoutTests.swift
//
//  INTE-008: the 14x10 grid must fit the space it is given on every screen, including the Duo's outer screen.

import SwiftUI
import XCTest
@testable import Astroship_Apple_Apps

final class BoardLayoutTests: XCTestCase {

    private func gridSize(cell: CGFloat) -> CGSize {
        CGSize(width: cell * 14 + 13 * BoardView.spacing, height: cell * 10 + 9 * BoardView.spacing)
    }

    func testTheGridAlwaysFitsTheSpaceItIsGiven() {
        let spaces: [CGSize] = [
            CGSize(width: 402, height: 300),   // iPhone portrait pane
            CGSize(width: 440, height: 380),   // iPhone landscape pane
            CGSize(width: 466, height: 678),   // Duo outer screen, points
            CGSize(width: 626, height: 890),   // Duo inner screen
            CGSize(width: 951, height: 669),   // Duo inner screen, sideways
            CGSize(width: 100, height: 80),
        ]
        for space in spaces {
            let cell = BoardView.cellSize(fitting: space)
            let grid = gridSize(cell: cell)
            XCTAssertLessThanOrEqual(grid.width, space.width, "grid is wider than \(space)")
            XCTAssertLessThanOrEqual(grid.height, space.height, "grid is taller than \(space)")
            XCTAssertGreaterThanOrEqual(cell, 1)
        }
    }

    func testCellIsTheLargestWholePointThatFits() {
        let space = CGSize(width: 402, height: 300)
        let cell = BoardView.cellSize(fitting: space)
        let bigger = gridSize(cell: cell + 1)
        XCTAssertTrue(bigger.width > space.width || bigger.height > space.height, "a larger cell would still fit")
    }

    func testAZeroSizedSpaceDoesNotCrash() {
        XCTAssertEqual(BoardView.cellSize(fitting: .zero), 1)
    }

    // The ship skin is decoration: drawing it must not change the size of the board (it once took all the space).
    func testShipSpritesDoNotChangeTheBoardSize() throws {
        var game = GameState()
        try game.placeShip(ShipAsset(), at: [GridPoint(x: 0, y: 0), GridPoint(x: 1, y: 0)])
        let space = CGSize(width: 900, height: 900)
        func size(ships: [PlacedShip]) -> CGSize {
            let board = BoardView(title: "My Fleet", grid: game.myGrid, layer: 0, hidesShips: false, cell: 20, ships: ships)
            let renderer = ImageRenderer(content: board)
            renderer.proposedSize = ProposedViewSize(space)
            var laidOut = CGSize.zero
            renderer.render { size, _ in laidOut = size }
            return laidOut
        }
        XCTAssertEqual(game.myShips.count, 1)
        XCTAssertGreaterThan(size(ships: []).height, 200, "the board was not laid out")
        XCTAssertEqual(size(ships: game.myShips), size(ships: []))
        XCTAssertLessThan(size(ships: game.myShips).height, space.height)
    }
}
