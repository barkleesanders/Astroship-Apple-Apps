//  BoardView.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  One 14x10 layer of a battle grid, drawn from real CellState values.
//  - INTE-003: every state is told apart by SHAPE and a TEXT LABEL, never by colour alone
//    (fog "F", empty "·", ship outline, hit "X", miss "O", radar "R").
//  - INTE-004: every cell has a VoiceOver label naming its position and state (counted from 1), and a hint and
//    an activate action when it can be fired at.
//  - INTE-006: honours Reduce Motion and the system's increased-contrast setting; glyphs follow Dynamic Type;
//    the cell size is measured from the real space, so it fits the Duo's inner and outer screens in either orientation.
//  - INTE-007 / MECH-002: finger touch, Apple Pencil and a pointer share one input path: aim by touching or
//    hovering, and the cell under the tip when it lifts is the one that is played.
//  - INTE-008: the SwiftUI grid is laid OVER the starry background, never baked into it.

import SwiftUI

/** BoardView draws one layer of a battle grid and turns touch, Apple Pencil and pointer input into a cell. */
struct BoardView: View {
    let title: String
    // grid[z][y][x]
    let grid: [[[CellState]]]
    // Which of the DEPTH layers to draw.
    let layer: Int
    // True for the opponent's grid: an unhit ship is drawn as fog.
    let hidesShips: Bool
    // Side of one square cell, in points. Use `cellSize(fitting:)` so the whole grid fits the space it is given.
    let cell: CGFloat
    // Nil makes the board read-only (my own fleet). Called with the cell the touch, Pencil or pointer lifted on.
    var onTap: ((GridPoint) -> Void)?
    // Placement mode: any cell can be tapped, not just fog.
    var tapsAnyCell = false
    // Called while a finger, Pencil or pointer is over the board with the aimed cell, and with nil when it leaves.
    var onAim: ((GridPoint?) -> Void)?
    // Cells to outline (the ship being placed). Only those on `layer` are drawn.
    var highlight: Set<GridPoint> = []
    // The fleet to draw with the Ember ship skin (ShipSkins/Ember sprites).
    // Only drawn when `hidesShips` is false: an opponent's unhit ships stay fog,
    // so the skin never leaks hidden information. Empty keeps the plain outline.
    var ships: [PlacedShip] = []

    static let spacing: CGFloat = 2

    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    @State private var aimed: GridPoint?

    /// The largest whole-point cell for which 14 columns by 10 rows fit inside `size`.
    /// Measured, not negotiated: nothing relies on `.aspectRatio`, so the grid cannot overflow the safe area
    /// on the Duo's narrower outer screen (INTE-008).
    static func cellSize(fitting size: CGSize) -> CGFloat {
        let columns = CGFloat(GRID_CONSTANTS.WIDTH)
        let rows = CGFloat(GRID_CONSTANTS.HEIGHT)
        let byWidth = (size.width - (columns - 1) * spacing) / columns
        let byHeight = (size.height - (rows - 1) * spacing) / rows
        return max(1, floor(min(byWidth, byHeight)))
    }

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            cells
        }
    }

    // The grid of cells with the shared touch / Pencil / pointer input on top.
    // The Ember sprites are an overlay, so they are laid out inside the grid and can never change its size:
    // `.position` takes all the space it is offered, and as a sibling of the grid it would move the board.
    private var cells: some View {
        let covered = hidesShips ? [] : EmberShipSkin.coveredCells(of: ships, layer: layer)
        return VStack(spacing: Self.spacing) {
            ForEach(0 ..< GRID_CONSTANTS.HEIGHT, id: \.self) { y in
                HStack(spacing: Self.spacing) {
                    ForEach(0 ..< GRID_CONSTANTS.WIDTH, id: \.self) { x in
                        let point = GridPoint(x: x, y: y, z: layer)
                        cellView(point, showsShipOutline: !covered.contains(point))
                    }
                }
            }
        }
        .overlay(alignment: .topLeading) {
            if !hidesShips, !ships.isEmpty { fleetSkin }
        }
        #if !os(tvOS)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    updateAim(BoardGeometry.cell(at: value.location, cell: cell, spacing: Self.spacing, layer: layer))
                }
                .onEnded { value in
                    let point = BoardGeometry.cell(at: value.location, cell: cell, spacing: Self.spacing, layer: layer)
                    updateAim(nil)
                    if let point, accepts(point) { onTap?(point) }
                }
        )
        .onContinuousHover { phase in
            switch phase {
            case let .active(location):
                updateAim(BoardGeometry.cell(at: location, cell: cell, spacing: Self.spacing, layer: layer))
            case .ended:
                updateAim(nil)
            }
        }
        #endif
    }

    // The ship sprites (decoration only, no hit testing) with the hit and placement marks redrawn above them,
    // so both stay readable on a hull.
    private var fleetSkin: some View {
        let ranks = EmberShipSkin.ranks(of: ships)
        return ZStack(alignment: .topLeading) {
            ForEach(Array(ships.enumerated()), id: \.offset) { index, ship in
                EmberShipSprite(ship: ship, rank: ranks[index], layer: layer, cell: cell, spacing: Self.spacing)
            }
            ForEach(0 ..< GRID_CONSTANTS.HEIGHT, id: \.self) { y in
                ForEach(0 ..< GRID_CONSTANTS.WIDTH, id: \.self) { x in
                    let point = GridPoint(x: x, y: y, z: layer)
                    ZStack {
                        if state(at: point) == .hit { HitMark(size: cell) }
                        if highlight.contains(point) { PlacementMark(size: cell) }
                    }
                    .frame(width: cell, height: cell)
                    .offset(x: CGFloat(x) * (cell + Self.spacing), y: CGFloat(y) * (cell + Self.spacing))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func updateAim(_ point: GridPoint?) {
        guard point != aimed else { return }
        aimed = point
        onAim?(point)
    }

    // True when a tap on `point` should be passed on.
    private func accepts(_ point: GridPoint) -> Bool {
        guard onTap != nil else { return false }
        return tapsAnyCell || state(at: point) == .fog
    }

    private func state(at point: GridPoint) -> CellState {
        guard point.isInBounds, grid.indices.contains(point.z) else { return .fog }
        let state = grid[point.z][point.y][point.x]
        return hidesShips ? state.asSeenOnEnemyGrid : state
    }

    @ViewBuilder
    private func cellView(_ point: GridPoint, showsShipOutline: Bool) -> some View {
        let state = state(at: point)
        let content = CellView(
            state: state,
            size: cell,
            highContrast: contrast == .increased,
            textScale: textScale,
            isAimed: aimed == point && accepts(point),
            isHighlighted: highlight.contains(point),
            showsShipOutline: showsShipOutline
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.label(at: point))
        if accepts(point), let onTap {
            #if os(tvOS)
            Button { onTap(point) } label: { content }
                .buttonStyle(.plain)
                .accessibilityHint("Fire at this cell.")
            #else
            content
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(tapsAnyCell ? "Double tap to place the ship here." : "Double tap to fire at this cell.")
                .accessibilityAction { onTap(point) }
            #endif
        } else {
            content
        }
    }
}

/** One cell: a shape plus a text label for its state.
*/
struct CellView: View {
    let state: CellState
    let size: CGFloat
    var highContrast = false
    // Dynamic Type factor, 1 at the default text size (INTE-006).
    var textScale: CGFloat = 1
    // A finger, Pencil or pointer is aiming at this cell.
    var isAimed = false
    // The cell belongs to the ship being placed.
    var isHighlighted = false
    // False when an Ember sprite covers this cell, replacing the outline.
    var showsShipOutline = true

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.white.opacity(isAimed ? 0.35 : 0.08))
            RoundedRectangle(cornerRadius: 2)
                .stroke(Color.white.opacity(highContrast ? 0.9 : 0.5), lineWidth: highContrast ? 2 : 1)
            switch state {
            case .ship where showsShipOutline:
                // INTE-003: a ship is an outline shape (or its Ember sprite).
                RoundedRectangle(cornerRadius: 3)
                    .stroke(Color.cyan, lineWidth: 2)
                    .padding(size * 0.15)
            case .hit:
                HitMark(size: size)
            case .miss:
                Image(systemName: "circle").font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(.white)
            default:
                EmptyView()
            }
            if isHighlighted {
                PlacementMark(size: size)
            }
            // The text label is always present, so colour is never the only signal.
            if state != .hit && state != .miss && state != .ship && !isHighlighted {
                Text(state.symbol)
                    .font(.system(size: BoardGeometry.glyphFontSize(cell: size, scale: textScale), weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(state == .fog ? 0.45 : 0.9))
            }
        }
        .frame(width: size, height: size)
    }
}

/** The X drawn on a hit cell. */
struct HitMark: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "xmark").font(.system(size: size * 0.6, weight: .bold)).foregroundStyle(.orange)
    }
}

/** The mark on a cell the ship being placed would cover: a dashed outline plus a diamond, not only a colour. */
struct PlacementMark: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3)
                .stroke(Color.yellow, style: StrokeStyle(lineWidth: 2, dash: [3, 2]))
                .padding(size * 0.08)
            Image(systemName: "diamond").font(.system(size: size * 0.4)).foregroundStyle(.yellow)
        }
    }
}
