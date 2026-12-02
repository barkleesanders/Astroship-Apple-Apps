//  ViewLogicTests.swift
//
//  MECH-002 / INTE-007 (finger, Pencil and pointer share one input path), INTE-004 (every control has a VoiceOver
//  label and hint), INTE-006 (Dynamic Type for cell glyphs), INTE-008 (adaptive layout, D-06), ELEC-005 (dark
//  starry look on every screen). The view tests read the view source for the structural rules, and test the pure
//  geometry directly.

import XCTest
@testable import Astroship_Apple_Apps

final class BoardGeometryTests: XCTestCase {

    // MARK: - Pencil / touch / pointer hit-testing

    func testAPointMapsToTheCellUnderIt() {
        // 20-point cells with 2-point gaps: the pitch is 22.
        XCTAssertEqual(BoardGeometry.cell(at: CGPoint(x: 1, y: 1), cell: 20, spacing: 2, layer: 0), GridPoint(x: 0, y: 0, z: 0))
        XCTAssertEqual(BoardGeometry.cell(at: CGPoint(x: 21, y: 21), cell: 20, spacing: 2, layer: 0), GridPoint(x: 0, y: 0, z: 0), "the gap goes to the cell before it")
        XCTAssertEqual(BoardGeometry.cell(at: CGPoint(x: 22, y: 44), cell: 20, spacing: 2, layer: 3), GridPoint(x: 1, y: 2, z: 3))
        XCTAssertEqual(BoardGeometry.cell(at: CGPoint(x: 13 * 22 + 5, y: 9 * 22 + 5), cell: 20, spacing: 2, layer: 0), GridPoint(x: 13, y: 9, z: 0))
    }

    func testPointsOutsideTheGridMapToNothing() {
        for point in [CGPoint(x: -0.5, y: 5), CGPoint(x: 5, y: -3), CGPoint(x: 14 * 22, y: 5), CGPoint(x: 5, y: 10 * 22), CGPoint(x: CGFloat.infinity, y: 0), CGPoint(x: 0, y: CGFloat.nan), CGPoint(x: -CGFloat.infinity, y: 0), CGPoint(x: 1e300, y: 1e300)] {
            XCTAssertNil(BoardGeometry.cell(at: point, cell: 20, spacing: 2, layer: 0), "\(point)")
        }
        XCTAssertNil(BoardGeometry.cell(at: CGPoint(x: 5, y: 5), cell: 0, spacing: 2, layer: 0))
    }

    func testEveryCellOfTheBoardIsReachableAtItsCentre() {
        for y in 0 ..< GRID_CONSTANTS.HEIGHT {
            for x in 0 ..< GRID_CONSTANTS.WIDTH {
                let centre = CGPoint(x: CGFloat(x) * 31 + 14, y: CGFloat(y) * 31 + 14)
                XCTAssertEqual(BoardGeometry.cell(at: centre, cell: 29, spacing: 2, layer: 1), GridPoint(x: x, y: y, z: 1))
            }
        }
    }

    // MARK: - INTE-006

    func testGlyphsFollowDynamicTypeButNeverOverflowTheCell() {
        XCTAssertEqual(BoardGeometry.glyphFontSize(cell: 20, scale: 1), 9, accuracy: 1e-9)
        XCTAssertGreaterThan(BoardGeometry.glyphFontSize(cell: 20, scale: 1.5), BoardGeometry.glyphFontSize(cell: 20, scale: 1))
        XCTAssertEqual(BoardGeometry.glyphFontSize(cell: 20, scale: 10), 16, accuracy: 1e-9, "capped at 80% of the cell")
        XCTAssertEqual(BoardGeometry.glyphFontSize(cell: 20, scale: 0.5), 9, accuracy: 1e-9, "smaller than default is not honoured, to stay legible")
        let sizes = stride(from: 1.0, through: 5.0, by: 0.25).map { BoardGeometry.glyphFontSize(cell: 24, scale: $0) }
        XCTAssertEqual(sizes, sizes.sorted(), "monotonic")
    }

    // MARK: - INTE-008 / D-06

    func testArrangementFollowsGeometryAndSizeClass() {
        // Landscape of any size: side by side.
        XCTAssertEqual(BoardGeometry.arrangement(size: CGSize(width: 800, height: 400), horizontalCompact: true), .sideBySide)
        XCTAssertEqual(BoardGeometry.arrangement(size: CGSize(width: 800, height: 400), horizontalCompact: false), .sideBySide)
        // Portrait phone (compact width): stacked.
        XCTAssertEqual(BoardGeometry.arrangement(size: CGSize(width: 390, height: 600), horizontalCompact: true), .stacked)
        // A regular-width window that is almost square (a wide Duo-class or iPad split view) has room for two boards.
        XCTAssertEqual(BoardGeometry.arrangement(size: CGSize(width: 700, height: 780), horizontalCompact: false), .sideBySide)
        // A narrow regular-width window (iPad slide-over) still stacks.
        XCTAssertEqual(BoardGeometry.arrangement(size: CGSize(width: 320, height: 700), horizontalCompact: false), .stacked)
    }

    func testBothPanesAlwaysFitTheSpaceInEveryArrangement() {
        for size in [CGSize(width: 390, height: 520), CGSize(width: 844, height: 300), CGSize(width: 700, height: 780), CGSize(width: 1200, height: 800)] {
            for compact in [true, false] {
                let gap: CGFloat = 12, title: CGFloat = 28
                let side = BoardGeometry.arrangement(size: size, horizontalCompact: compact) == .sideBySide
                let pane = side ? CGSize(width: (size.width - gap) / 2, height: size.height - title)
                                : CGSize(width: size.width, height: (size.height - gap) / 2 - title)
                let cell = BoardView.cellSize(fitting: pane)
                let gridWidth = CGFloat(GRID_CONSTANTS.WIDTH) * cell + CGFloat(GRID_CONSTANTS.WIDTH - 1) * BoardView.spacing
                let gridHeight = CGFloat(GRID_CONSTANTS.HEIGHT) * cell + CGFloat(GRID_CONSTANTS.HEIGHT - 1) * BoardView.spacing
                if cell > 1 {
                    XCTAssertLessThanOrEqual(gridWidth, pane.width + 0.001, "\(size) compact=\(compact)")
                    XCTAssertLessThanOrEqual(gridHeight, pane.height + 0.001, "\(size) compact=\(compact)")
                }
            }
        }
    }
}

final class AccessibilityCatalogTests: XCTestCase {

    private var viewsDirectory: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Astroship-Apple-Apps/Views")
    }

    private func viewSources() throws -> [(name: String, lines: [String])] {
        try FileManager.default.contentsOfDirectory(at: viewsDirectory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
            .map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8).components(separatedBy: "\n")) }
    }

    func testEveryControlHasADistinctLabelAndAHintThatDoesNotJustRepeatIt() {
        let controls = A11yControl.allCases
        XCTAssertEqual(Set(controls.map(\.label)).count, controls.count, "two controls share a VoiceOver label")
        for control in controls {
            XCTAssertFalse(control.label.isEmpty)
            XCTAssertGreaterThan(control.hint.count, control.label.count / 2, "\(control) hint is too thin")
            XCTAssertNotEqual(control.hint.lowercased(), control.label.lowercased())
            XCTAssertTrue(control.hint.hasSuffix("."), "\(control) hint should be a sentence")
        }
    }

    /// INTE-004: every Button, Picker, Toggle, Slider, TextField and NavigationLink in Views/ gets its label and hint
    /// from the catalog (`.a11y(`) or sets `.accessibilityHint` itself, within the next dozen lines.
    func testEveryInteractiveControlInTheViewsHasALabelAndHint() throws {
        let controlStart = try NSRegularExpression(pattern: #"\b(Button|Picker|Toggle|Slider|TextField|NavigationLink)\s*\("#)
        var missing: [String] = []
        var found = 0
        for (name, lines) in try viewSources() {
            for (index, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.hasPrefix("//"), !trimmed.hasPrefix("///"),
                      controlStart.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil else { continue }
                found += 1
                let window = lines[index ..< min(lines.count, index + 12)].joined(separator: "\n")
                if !(window.contains(".a11y(") || window.contains(".accessibilityHint(")) {
                    missing.append("\(name):\(index + 1) \(trimmed)")
                }
            }
        }
        XCTAssertGreaterThan(found, 15, "the scan found suspiciously few controls")
        XCTAssertEqual(missing, [], "controls without a VoiceOver hint")
    }

    /// ELEC-005: every screen puts the starry dark background behind itself, and the app forces the dark scheme.
    func testEveryScreenIsDarkAndStarry() throws {
        let sources = Dictionary(uniqueKeysWithValues: try viewSources().map { ($0.name, $0.lines.joined(separator: "\n")) })
        for screen in ["ContentView.swift", "SoloSetupView.swift", "SoloBattleView.swift", "MatchHistoryView.swift", "OnlineBattleView.swift"] {
            XCTAssertTrue(sources[screen]?.contains(".starryScreen()") ?? false, "\(screen) is not dark and starry")
        }
        XCTAssertTrue(sources["StarryScreen.swift"]?.contains(".preferredColorScheme(.dark)") ?? false)
        let app = try String(contentsOf: viewsDirectory.deletingLastPathComponent().appendingPathComponent("MyApp.swift"), encoding: .utf8)
        XCTAssertTrue(app.contains(".preferredColorScheme(.dark)"))
    }

    /// INTE-004: the board's cells are announced from 1, whatever the model counts from.
    func testBoardCellsAreAnnouncedFromOne() {
        XCTAssertEqual(CellState.hit.label(at: GridPoint(x: 0, y: 0, z: 0)), "Row 1, Column 1, Layer 1, hit")
        XCTAssertEqual(CellState.fog.label(at: GridPoint(x: 13, y: 9, z: 3)), "Row 10, Column 14, Layer 4, fog")
    }
}
