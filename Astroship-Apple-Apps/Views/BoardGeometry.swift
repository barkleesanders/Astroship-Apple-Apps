//  BoardGeometry.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Pure geometry behind the board, so the rules can be tested without a screen: which cell is under a touch or an
//  Apple Pencil tip (MECH-002, INTE-007), how big a glyph may grow with Dynamic Type (INTE-006), and whether two
//  panes sit side by side or stacked (INTE-008, DECISIONS D-06).

import CoreGraphics
import Foundation

/** BoardGeometry is the pure arithmetic behind the board: which cell is under a point, glyph size, and pane arrangement. */
nonisolated enum BoardGeometry {

    /// The cell under a point measured from the top-left of the grid, or nil when the point is outside the grid.
    /// A touch in the 2-point gap between cells goes to the cell on its left / above, so no touch is lost.
    static func cell(at point: CGPoint, cell: CGFloat, spacing: CGFloat, layer: Int) -> GridPoint? {
        // Compared as numbers before any Int conversion: an infinite or NaN point (a gesture glitch) must not trap.
        guard cell > 0, point.x.isFinite, point.y.isFinite, point.x >= 0, point.y >= 0 else { return nil }
        let pitch = cell + spacing
        let column = floor(point.x / pitch), row = floor(point.y / pitch)
        guard column < CGFloat(GRID_CONSTANTS.WIDTH), row < CGFloat(GRID_CONSTANTS.HEIGHT) else { return nil }
        return GridPoint(x: Int(column), y: Int(row), z: layer)
    }

    /// Font size for a cell's text glyph: 45% of the cell at the default text size, growing with Dynamic Type
    /// (`scale` is 1 at the default size) but never past 80% of the cell, so the glyph always fits (INTE-006).
    static func glyphFontSize(cell: CGFloat, scale: CGFloat) -> CGFloat {
        min(cell * 0.8, cell * 0.45 * max(scale, 1))
    }

    // How the two boards are arranged.
    enum Arrangement: Equatable {
        case sideBySide
        case stacked
    }

    /// Two panes side by side when the space is wider than tall; stacked otherwise. A compact-width window that
    /// is taller than wide always stacks. Keyed to the geometry and the size class, because no public fold API
    /// exists for a dual-screen iPhone (D-06).
    static func arrangement(size: CGSize, horizontalCompact: Bool) -> Arrangement {
        if size.width > size.height { return .sideBySide }
        // A tall window that is regular width (iPad portrait, wide Duo-class window) still has room for two
        // boards side by side when it is clearly wider than one board needs: 2 x 14 cells + gap.
        if !horizontalCompact, size.width >= size.height * 0.85 { return .sideBySide }
        return .stacked
    }
}
