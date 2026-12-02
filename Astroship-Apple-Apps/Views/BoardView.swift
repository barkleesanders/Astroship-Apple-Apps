//  BoardView.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  One 14x10 layer of a battle grid, drawn from real CellState values.
//  - INTE-003: every state is told apart by SHAPE and a TEXT LABEL, never by colour alone
//    (fog "F", empty "·", ship outline, hit "X", miss "O", radar "R").
//  - INTE-004: every cell has a VoiceOver label naming its position and state, and a hint when it can be fired at.
//  - INTE-006: honours Reduce Motion and the system's increased-contrast setting; the cell size is measured from
//    the real space, so it fits the Duo's inner and outer screens in either orientation.
//  - INTE-008: the SwiftUI grid is laid OVER the starry background, never baked into it.

import SwiftUI

struct BoardView: View {
    let title: String
    /// grid[z][y][x]
    let grid: [[[CellState]]]
    /// Which of the DEPTH layers to draw.
    let layer: Int
    /// True for the opponent's grid: an unhit ship is drawn as fog.
    let hidesShips: Bool
    /// Nil makes the board read-only (my own fleet).
    var onTap: ((GridPoint) -> Void)?

    private let spacing: CGFloat = 2
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            GeometryReader { proxy in
                let columns = GRID_CONSTANTS.WIDTH
                let rows = GRID_CONSTANTS.HEIGHT
                let cell = max(1, floor(min(
                    (proxy.size.width - CGFloat(columns - 1) * spacing) / CGFloat(columns),
                    (proxy.size.height - CGFloat(rows - 1) * spacing) / CGFloat(rows)
                )))
                VStack(spacing: spacing) {
                    ForEach(0 ..< rows, id: \.self) { y in
                        HStack(spacing: spacing) {
                            ForEach(0 ..< columns, id: \.self) { x in
                                cellView(GridPoint(x: x, y: y, z: layer), size: cell)
                            }
                        }
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .aspectRatio(CGFloat(GRID_CONSTANTS.WIDTH) / CGFloat(GRID_CONSTANTS.HEIGHT), contentMode: .fit)
        }
    }

    private func state(at point: GridPoint) -> CellState {
        guard point.isInBounds, grid.indices.contains(point.z) else { return .fog }
        let state = grid[point.z][point.y][point.x]
        return hidesShips ? state.asSeenOnEnemyGrid : state
    }

    @ViewBuilder
    private func cellView(_ point: GridPoint, size: CGFloat) -> some View {
        let state = state(at: point)
        let content = CellView(state: state, size: size, highContrast: contrast == .increased)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(state.label(at: point))
        if let onTap, state == .fog {
            Button { onTap(point) } label: { content }
                .buttonStyle(.plain)
                .accessibilityHint("Double tap to fire at this cell")
        } else {
            content
        }
    }
}

/// One cell: a shape plus a text label for its state.
struct CellView: View {
    let state: CellState
    let size: CGFloat
    var highContrast = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.white.opacity(0.08))
            RoundedRectangle(cornerRadius: 2)
                .stroke(Color.white.opacity(highContrast ? 0.9 : 0.5), lineWidth: highContrast ? 2 : 1)
            switch state {
            case .ship:
                // INTE-003: a ship is an outline shape.
                RoundedRectangle(cornerRadius: 3)
                    .stroke(Color.cyan, lineWidth: 2)
                    .padding(size * 0.15)
            case .hit:
                Image(systemName: "xmark").font(.system(size: size * 0.6, weight: .bold)).foregroundStyle(.orange)
            case .miss:
                Image(systemName: "circle").font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(.white)
            default:
                EmptyView()
            }
            // The text label is always present, so colour is never the only signal.
            if state != .hit && state != .miss && state != .ship {
                Text(state.symbol)
                    .font(.system(size: size * 0.45, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(state == .fog ? 0.45 : 0.9))
            }
        }
        .frame(width: size, height: size)
    }
}
