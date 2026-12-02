// GameAI.swift
//
// Created by Ahmed on 2026-11-17
// For support email dev@astroship.store at Sol-X LLC
// Requirements doc: https://github.com/Sol-X-LLC/Astroship-Product-Requirements-Document

// Two computer opponents for solo human play:
// - DumbScanAI  fires at random (SOFT-008)
// - CrissCrossAI  smarter algorithm (SOFT-007)
//
// THE BOARD lives in Astroship-Apple0Apps/Core/GridPoint, CellState, GameState:
// - Origin (0, 0, 0) is the top-left of the front layer using https://en.wikipedia.org/wiki/Right-hand_rule
// - x = column,   left to right           (0 up to Grid.WIDTH)
// - y = row,          top to bottom      (0 up to Grid.HEIGHT)
// - z = layer,        into the screen    (0 up toGrid. DEPTH)
//
// FAIR PLAY  (SOFT-012):
// The AI only reads cells that are revealed (a hit or a miss). A hidden ship looks exactly like empty water to it, so it cannot cheat.

// Standard libraries
import Foundation               // TODO


/** SeededGenerator struct creates reproducible random numbers , the same seed alwaysgives the same sequence of numbers (SOFT-010).
    - Swift's built-in random cannot be given a "seed", and without a seed, a test could never replay the samegame twice.
*/
nonisolated struct SeededGenerator: RandomNumberGenerator, Codable, Equatable {
    // The whole generator state. It is a single number, so a match in progress can be saved and resumed
    // shot for shot (ELEC-010).
    private(set) var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    /// The next 64 random bits. The same seed always gives the same sequence.
    mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}


/** The computer-opponent "protocol" (an interface)
    - For adding a new computer opponent in the future (e.g. Local Apple-Intelligence foundation model)
*/
nonisolated protocol GameAI: Sendable {
    
    var name: String { get } /// Name of "DumbScan" or "CrissCross".

    /// The next cell this AI fires at.
    ///   game   = the current match
    ///   side   = whose grid the AI is shooting at
    ///   random = the seeded dice, so a game can replay
    func nextShot(on game: GameState,
                  firingAt side: Side,
                  using random: inout SeededGenerator) -> GridPoint

    /// The same choice as `nextShot`, for opponents that need to wait for an answer (the on-device model).
    /// Every other AI uses the default, which calls `nextShot`.
    func chooseShot(on game: GameState,
                    firingAt side: Side,
                    using random: inout SeededGenerator) async -> GridPoint
}

nonisolated extension GameAI {
    /// Default: the synchronous choice.
    func chooseShot(on game: GameState,
                    firingAt side: Side,
                    using random: inout SeededGenerator) async -> GridPoint {
        nextShot(on: game, firingAt: side, using: &random)
    }

    /// Adapter with the signature SOFT-006 names, `nextShot(on:rng:)`: the AI plays the computer, so it fires
    /// at the human's grid (`.me`). `nextShot(on:firingAt:using:)` is the general form (DECISIONS D-08).
    func nextShot(on game: GameState, rng: inout SeededGenerator) -> GridPoint {
        nextShot(on: game, firingAt: .me, using: &rng)
    }
}


/// Helper function to determine what firing direction:
/// - firing at .opponent -> the opponent's grid
/// - firing at .me             -> my grid
nonisolated func grid(of game: GameState, _ side: Side) -> [[[CellState]]] {
    side == .me ? game.myGrid : game.opponentGrid
}


/// Helper function to determine the ships sitting on that grid:
/// - Used ONLY to see which ships are already sunk, never to find ships that are still hidden.
nonisolated func ships(of game: GameState, _ side: Side) -> [PlacedShip] {
    side == .me ? game.myShips : game.opponentShips
}

/// Helper function to deterimne every cell the computer-opponent is still allowed to fire at:
/// - "Unknown" means a cell it has not resolved yet.
/// - Fog (blank water) and an un-hit ship both look the same to the AI, so a hidden ship gives it no secret.
nonisolated func unknownCells(on grid: [[[CellState]]], depth: Int = GRID_CONSTANTS.DEPTH) -> [GridPoint] {
    var result: [GridPoint] = []
    for z in 0 ..< min(depth, GRID_CONSTANTS.DEPTH) {
        for y in 0 ..< GRID_CONSTANTS.HEIGHT {
            for x in 0 ..< GRID_CONSTANTS.WIDTH {
                let cell = grid[z][y][x]
                if cell == .fog || cell == .ship {
                    result.append(GridPoint(x: x, y: y, z: z))
                }
            }
        }
    }
    return result
}


// Returned by an AI that has no legal cell left (the game is over). It is off the board on purpose, so
// `GameState.fire` throws `.outOfBounds` for it and changes nothing.
nonisolated let noShotLeft = GridPoint(x: -1, y: -1, z: -1)


/// Helper function to deterimne if a point on the board is still unknown  / valid point to fire at
nonisolated func isUnknown(_ point: GridPoint, on grid: [[[CellState]]], depth: Int = GRID_CONSTANTS.DEPTH) -> Bool {
    guard point.isPlayable(depth: depth) else { return false }
    let cell = grid[point.z][point.y][point.x]
    return cell == .fog || cell == .ship
}

/// The six cells touching a 3D cell:
/// - Directions of left, right, up, down, and the layers into and out screen
/// - Some may be off the board; callers filter those out.
nonisolated func neighbours(of point: GridPoint) -> [GridPoint] {
    [
        GridPoint(x: point.x - 1, y: point.y,     z: point.z),
        GridPoint(x: point.x + 1, y: point.y,     z: point.z),
        GridPoint(x: point.x,     y: point.y - 1, z: point.z),
        GridPoint(x: point.x,     y: point.y + 1, z: point.z),
        GridPoint(x: point.x,     y: point.y,     z: point.z - 1),
        GridPoint(x: point.x,     y: point.y,     z: point.z + 1),
    ]
}


/** DumbScanAI  fires at random (SOFT-008)
    - Fires at a random square it has not tried yet. No memory. No strategy.
    - It is the "easy" opponent, and the baseline that tests measure the smarter algorithm against.
*/
nonisolated struct DumbScanAI: GameAI {
    let name = "DumbScan"

    /// CrissCross: usually a considered shot (finish a wounded ship, else the checkerboard); sometimes a mistake, by skill level.
    func nextShot(on game: GameState,
                  firingAt side: Side,
                  using random: inout SeededGenerator) -> GridPoint {

        // 1. Get every square we are still allowed to fire at.
        let choices = unknownCells(on: grid(of: game, side), depth: game.playableDepth)

        // 2. Pick one at random, and fire there. There is always at least one square left until the game ends.
        //    If there is none (the game is already over) return an off-board point, which GameState.fire rejects
        //    by throwing (SOFT-011) instead of the AI trapping on a force-unwrap.
        return choices.randomElement(using: &random) ?? noShotLeft
    }
}

// The cells next to a hit on a ship that is not sunk yet, which are still unknown.
// - Shared by every AI that has a TARGET mode, so finishing a wounded ship works the same way everywhere.
// - Empty when no ship is wounded.
/// Every unknown cell next to a hit on a ship that is not sunk yet.
nonisolated func woundedCandidates(on board: [[[CellState]]],
                                   ships: [PlacedShip],
                                   depth: Int) -> [GridPoint] {
    // Squares belonging to ships that are already sunk. We stop chasing those, so the AI goes back to hunting.
    let sunkCells = Set(ships.filter { $0.isSunk }.flatMap { $0.cells })
    var candidates: [GridPoint] = []
    for z in 0 ..< min(depth, GRID_CONSTANTS.DEPTH) {
        for y in 0 ..< GRID_CONSTANTS.HEIGHT {
            for x in 0 ..< GRID_CONSTANTS.WIDTH {
                let point = GridPoint(x: x, y: y, z: z)
                guard board[z][y][x] == .hit, !sunkCells.contains(point) else { continue }
                for next in neighbours(of: point) where isUnknown(next, on: board, depth: depth) {
                    candidates.append(next)
                }
            }
        }
    }
    return candidates
}

/** CrissCrossAI  smarter algorithm (SOFT-007) with two modes:
    - TARGET, If a ship has been hit but not sunk yet, fire right next to that hit to finish it off.
    - HUNT, Otherwise, search smartly. Every ship is at least two squares long, so it
      must sit on at least one "checkerboard" square (one where x + y + z is an even number).
      Firing only on those still finds every ship, using about half the shots.
    - Skill level (SOFT-009, DECISIONS D-03): level 10 never errs. Every level below adds 4% to the chance
      that a shot ignores both modes and goes to a random unknown cell, so level 1 errs on 36% of shots.
      The dice are only rolled when the chance is above zero, so level 10 plays exactly as before.
*/
nonisolated struct CrissCrossAI: GameAI {
    let name = "CrissCross"
    // 1 to 10 (0 is clamped to 1 here; level 0 is DumbScan).
    let skillLevel: Int

    init(skillLevel: Int = SoloSettings.skillRange.upperBound) {
        self.skillLevel = min(max(skillLevel, SoloSettings.playerSkillRange.lowerBound), SoloSettings.skillRange.upperBound)
    }

    // The chance, 0 to 0.36, that a shot is a mistake instead of a considered move.
    var errorRate: Double {
        Double(SoloSettings.skillRange.upperBound - skillLevel) * 0.04
    }

    /// DumbScan: any unknown cell, at random.
    func nextShot(on game: GameState,
                  firingAt side: Side,
                  using random: inout SeededGenerator) -> GridPoint {
        let board = grid(of: game, side)
        let depth = game.playableDepth

        // A mistake: any unknown cell, chosen without thinking.
        if errorRate > 0, Double.random(in: 0 ..< 1, using: &random) < errorRate,
           let blind = unknownCells(on: board, depth: depth).randomElement(using: &random) {
            return blind
        }

        // Mood 1: finish a wounded ship, if there is one.
        let wounded = woundedCandidates(on: board, ships: ships(of: game, side), depth: depth)
        if let shot = wounded.randomElement(using: &random) {
            return shot
        }

        // Mood 2: otherwise, hunt on the checkerboard.
        return hunt(on: board, depth: depth, using: &random)
    }

    // Fires on a checkerboard square (x + y + z is even), if somehow none is left, falls back to any open square.
    private func hunt(on board: [[[CellState]]],
                      depth: Int,
                      using random: inout SeededGenerator) -> GridPoint {
        let unknown = unknownCells(on: board, depth: depth)
        let checkerboard = unknown.filter { ($0.x + $0.y + $0.z) % 2 == 0 }
        let pool = checkerboard.isEmpty ? unknown : checkerboard
        return pool.randomElement(using: &random) ?? noShotLeft
    }
}


/** Placing the computer's fleet, before the battle, the AI puts its ships down.
    - `placeFleet` uses every footprint the PRD names (SOFT-013): each ship takes a random allowed shape
      (I, T, X or Y) in a random orientation. `placeStraightFleet` keeps the old straight-line fleet.
    - Seven ships, lengths 2 to 5 (`FleetSpec.lengths`).
    - A 2D-only match (SOFT-023) places everything flat in layer 0.
*/
nonisolated enum AIFleet {

    // Seven straight ships, lengths 2 to 5. The same lengths as `FleetSpec.lengths`.
    static let straightLengths = FleetSpec.lengths

    // Thrown if a ship somehow cannot be placed.
    enum PlacementError: Error {
        case couldNotPlace(length: Int)
    }

    /// Places the whole fleet on one side of the board, every ship a straight line.
    static func placeStraightFleet(on game: inout GameState,
                                   forOpponent: Bool,
                                   using random: inout SeededGenerator) throws {
        for length in straightLengths {
            try placeOneShip(length: length,
                             on: &game,
                             forOpponent: forOpponent,
                             shapes: [.I],
                             using: &random)
        }
    }

    /// Places the whole fleet on one side of the board, each ship in a random footprint and orientation.
    static func placeFleet(on game: inout GameState,
                           forOpponent: Bool,
                           using random: inout SeededGenerator) throws {
        for length in FleetSpec.lengths {
            try placeOneShip(length: length,
                             on: &game,
                             forOpponent: forOpponent,
                             shapes: ShipShape.shapes(forLength: length),
                             using: &random)
        }
    }

    // Tries random spots until the ship fits with no overlap.
    private static func placeOneShip(length: Int,
                                     on game: inout GameState,
                                     forOpponent: Bool,
                                     shapes: [ShipShape],
                                     using random: inout SeededGenerator) throws {
        let depth = game.playableDepth
        for _ in 0 ..< 1000 {
            guard let shape = shapes.randomElement(using: &random) else { break }
            let orientations = ShipFootprint.orientations(of: shape, length: length, only2D: depth == 1)
            guard !orientations.isEmpty else { continue }
            let index = Int.random(in: 0 ..< orientations.count, using: &random)
            let anchor = GridPoint(x: Int.random(in: 0 ..< GRID_CONSTANTS.WIDTH, using: &random),
                                   y: Int.random(in: 0 ..< GRID_CONSTANTS.HEIGHT, using: &random),
                                   z: Int.random(in: 0 ..< depth, using: &random))
            guard let cells = ShipFootprint.cells(shape: shape, length: length, orientation: index,
                                                  anchor: anchor, playableDepth: depth) else { continue }

            var ship = ShipAsset()
            ship.length = length
            ship.shape = shape.rawValue

            // GameState rejects an overlap by throwing. If it does, just try another random spot.
            do {
                try game.placeShip(ship, at: cells, forOpponent: forOpponent)
                return
            } catch {
                continue
            }
        }

        // 1000 tries all failed. On a near-empty board this never happens, so reaching here means something is wrong.
        throw PlacementError.couldNotPlace(length: length)
    }
}
