//  AccessibilityTests.swift
//
//  INTE-003 (shape and label, never colour alone) and INTE-004 (a VoiceOver label for every CellState),
//  as SYSA-001 requires. Also the hidden-information rule for the screen (SOFT-012's twin).

import XCTest
@testable import Astroship_Apple_Apps

final class AccessibilityTests: XCTestCase {

    func testEveryCellStateHasADistinctSymbolAndWord() {
        let symbols = CellState.allCases.map(\.symbol)
        let words = CellState.allCases.map(\.accessibilityLabel)
        XCTAssertEqual(Set(symbols).count, CellState.allCases.count, "two states share a symbol")
        XCTAssertEqual(Set(words).count, CellState.allCases.count, "two states share a VoiceOver word")
    }

    func testPRDSymbolsForEachState() {
        // INTE-003: fog "F", empty "·", hit "X", miss "O", radar "R" (ship is drawn as an outline shape).
        XCTAssertEqual(CellState.fog.symbol, "F")
        XCTAssertEqual(CellState.empty.symbol, "·")
        XCTAssertEqual(CellState.hit.symbol, "X")
        XCTAssertEqual(CellState.miss.symbol, "O")
        XCTAssertEqual(CellState.radar.symbol, "R")
    }

    func testVoiceOverLabelNamesPositionAndStateForEveryCell() {
        let point = GridPoint(x: 4, y: 3, z: 1)
        for state in CellState.allCases {
            let label = state.label(at: point)
            // The board is zero-based; people hear it from 1 (D-04): (4, 3, 1) is Row 4, Column 5, Layer 2.
            XCTAssertTrue(label.contains("Row 4"), label)
            XCTAssertTrue(label.contains("Column 5"), label)
            XCTAssertTrue(label.contains("Layer 2"), label)
            XCTAssertTrue(label.hasSuffix(state.accessibilityLabel), label)
        }
    }

    func testLabelsNeverRelyOnColourNames() {
        let colours = ["red", "green", "blue", "yellow", "orange", "cyan", "white", "black", "grey", "gray"]
        for state in CellState.allCases {
            for colour in colours {
                XCTAssertFalse(state.accessibilityLabel.lowercased().contains(colour), "\(state) label names a colour")
            }
        }
    }

    func testAnUnhitShipLooksLikeFogOnTheEnemyGrid() {
        XCTAssertEqual(CellState.ship.asSeenOnEnemyGrid, .fog)
        for state in CellState.allCases where state != .ship {
            XCTAssertEqual(state.asSeenOnEnemyGrid, state, "\(state) is public information and must stay visible")
        }
    }
}
