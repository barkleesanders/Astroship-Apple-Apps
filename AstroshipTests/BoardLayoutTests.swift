//  BoardLayoutTests.swift
//
//  INTE-008: the 14x10 grid must fit the space it is given on every screen, including the Duo's outer screen.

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
}
