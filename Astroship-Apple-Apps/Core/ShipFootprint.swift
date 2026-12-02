//  ShipFootprint.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Pure Swift. The ship footprints SOFT-013 asks for (I, X, T or Y per ship length 2 to 5), decided in
//  docs/DECISIONS.md D-01 because the PRD diagram is ambiguous. Every footprint is a canonical flat shape
//  that can be rotated and reflected anywhere on the 14x10x4 board.

import Foundation

/** One of the four footprints the PRD names (SHIP_CONSTANTS.PHYSICAL_SHAPE).
    - I is a straight line, T has a bar with a stem, X is a plus sign, Y is a line with a side bump.
    - Which shapes a ship of a given length may take is fixed by `ShipShape.shapes(forLength:)`.
*/
nonisolated enum ShipShape: String, Codable, CaseIterable, Equatable {
    case I
    case X
    case T
    case Y

    /// The shapes allowed for a ship of this length: length 2 and 3 are straight, 4 may also be a T, 5 may be any.
    static func shapes(forLength length: Int) -> [ShipShape] {
        switch length {
        case 2, 3: [.I]
        case 4: [.I, .T]
        case 5: [.I, .X, .T, .Y]
        default: []
        }
    }

    /// The canonical flat cells of the shape (z is always 0), before any rotation or reflection.
    /// Returns an empty list when this shape does not exist at `length`.
    func canonicalCells(length: Int) -> [GridPoint] {
        guard Self.shapes(forLength: length).contains(self) else { return [] }
        switch self {
        case .I:
            return (0 ..< length).map { GridPoint(x: $0, y: 0, z: 0) }
        case .T where length == 4:
            return [(0, 0), (1, 0), (2, 0), (1, 1)].map { GridPoint(x: $0.0, y: $0.1, z: 0) }
        case .T:
            return [(0, 0), (1, 0), (2, 0), (1, 1), (1, 2)].map { GridPoint(x: $0.0, y: $0.1, z: 0) }
        case .X:
            return [(1, 0), (0, 1), (1, 1), (2, 1), (1, 2)].map { GridPoint(x: $0.0, y: $0.1, z: 0) }
        case .Y:
            return [(1, 0), (1, 1), (1, 2), (1, 3), (0, 1)].map { GridPoint(x: $0.0, y: $0.1, z: 0) }
        }
    }
}

/** Every placement of a footprint on the board.
    - An orientation is the shape rotated and/or reflected, shifted so its smallest x, y and z are 0.
    - Orientations that lie flat in one layer come first, so a 2D-only game (SOFT-023) uses a prefix of the list.
*/
nonisolated enum ShipFootprint {

    // The 48 signed axis permutations: the 24 rotations and the 24 reflections of a cube.
    private static let transforms: [(Int, Int, Int) -> (Int, Int, Int)] = {
        var result: [(Int, Int, Int) -> (Int, Int, Int)] = []
        let permutations = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
        for permutation in permutations {
            for signs in 0 ..< 8 {
                let sx = signs & 1 == 0 ? 1 : -1
                let sy = signs & 2 == 0 ? 1 : -1
                let sz = signs & 4 == 0 ? 1 : -1
                result.append { x, y, z in
                    let v = [x, y, z]
                    return (v[permutation[0]] * sx, v[permutation[1]] * sy, v[permutation[2]] * sz)
                }
            }
        }
        return result
    }()

    // Shifts a cell list so its smallest x, y and z are 0, and sorts it, so equal shapes compare equal.
    private static func normalized(_ cells: [GridPoint]) -> [GridPoint] {
        let minX = cells.map(\.x).min() ?? 0
        let minY = cells.map(\.y).min() ?? 0
        let minZ = cells.map(\.z).min() ?? 0
        return cells
            .map { GridPoint(x: $0.x - minX, y: $0.y - minY, z: $0.z - minZ) }
            .sorted { ($0.z, $0.y, $0.x) < ($1.z, $1.y, $1.x) }
    }

    /// All distinct orientations of `shape` at `length`, flat ones first, in a fixed order.
    /// - Parameter only2D: keep only the orientations that lie in a single layer (SOFT-023).
    static func orientations(of shape: ShipShape, length: Int, only2D: Bool = false) -> [[GridPoint]] {
        let canonical = shape.canonicalCells(length: length)
        guard !canonical.isEmpty else { return [] }
        var seen: Set<[GridPoint]> = []
        var found: [[GridPoint]] = []
        for transform in transforms {
            let moved = canonical.map { cell -> GridPoint in
                let (x, y, z) = transform(cell.x, cell.y, cell.z)
                return GridPoint(x: x, y: y, z: z)
            }
            let flat = normalized(moved)
            if seen.insert(flat).inserted { found.append(flat) }
        }
        let isFlat: ([GridPoint]) -> Bool = { cells in cells.allSatisfy { $0.z == 0 } }
        let sorted = found.sorted { lhs, rhs in
            let lf = isFlat(lhs), rf = isFlat(rhs)
            if lf != rf { return lf }
            return lhs.map { [$0.z, $0.y, $0.x] }.lexicographicallyPrecedes(rhs.map { [$0.z, $0.y, $0.x] }, by: { $0.lexicographicallyPrecedes($1) })
        }
        return only2D ? sorted.filter(isFlat) : sorted
    }

    /// The board cells of orientation `index` with its smallest corner at `anchor`.
    /// Returns nil when the index is invalid or any cell would fall outside the playable board.
    static func cells(shape: ShipShape,
                      length: Int,
                      orientation index: Int,
                      anchor: GridPoint,
                      playableDepth: Int = GRID_CONSTANTS.DEPTH) -> [GridPoint]? {
        let all = orientations(of: shape, length: length, only2D: playableDepth == 1)
        guard all.indices.contains(index) else { return nil }
        let placed = all[index].map { GridPoint(x: anchor.x + $0.x, y: anchor.y + $0.y, z: anchor.z + $0.z) }
        guard placed.allSatisfy({ $0.isPlayable(depth: playableDepth) }) else { return nil }
        return placed
    }
}

/** The seven ships every fleet has (SOFT-013), as lengths 2 to 5. The player chooses each ship's shape.
*/
nonisolated enum FleetSpec {
    static let lengths = [2, 2, 3, 3, 4, 4, 5]
}
