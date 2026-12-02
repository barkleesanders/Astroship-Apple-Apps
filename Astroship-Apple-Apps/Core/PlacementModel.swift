//  PlacementModel.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Pure Swift. The state behind manual ship placement (SOFT-013, INTE-007): which ship is being placed, which
//  footprint and orientation it has, where its corner is, and the plans already accepted. A view only draws it.
//  Finger touch, Apple Pencil, keyboard and VoiceOver all call the same methods.

import Foundation

/// One ship the player has placed: its asset and the exact board cells.
nonisolated struct PlacedShipPlan: Equatable, Codable {
    var asset: ShipAsset
    var cells: [GridPoint]
}

/** Manual placement of the seven-ship fleet.
    - Ships are placed in `FleetSpec.lengths` order, longest last. The player picks a shape (`shapes`) and cycles
      the orientation, then taps the board; `place(at:)` validates through GameState itself, so a manual fleet
      obeys exactly the same rules as the computer's (never trust a view).
*/
nonisolated struct PlacementModel: Equatable {
    /// The board rules the plans are validated against, including the 2D-only depth (SOFT-023).
    private(set) var game: GameState
    private(set) var plans: [PlacedShipPlan] = []
    private(set) var shape: ShipShape
    private(set) var orientationIndex = 0

    init(playableDepth: Int = GRID_CONSTANTS.DEPTH) {
        game = GameState(playableDepth: playableDepth)
        shape = ShipShape.shapes(forLength: FleetSpec.lengths[0])[0]
    }

    /// The ship waiting to be placed, or nil once all seven are down.
    var currentLength: Int? {
        plans.count < FleetSpec.lengths.count ? FleetSpec.lengths[plans.count] : nil
    }

    var isComplete: Bool { plans.count == FleetSpec.lengths.count }

    /// Shapes the current ship may take.
    var shapes: [ShipShape] {
        currentLength.map { ShipShape.shapes(forLength: $0) } ?? []
    }

    /// Orientations of the current shape (flat ones first).
    var orientations: [[GridPoint]] {
        guard let length = currentLength else { return [] }
        return ShipFootprint.orientations(of: shape, length: length, only2D: game.playableDepth == 1)
    }

    /// Picks a footprint for the current ship and restarts the orientation. Ignored when the shape is not allowed.
    mutating func select(_ newShape: ShipShape) {
        guard shapes.contains(newShape) else { return }
        shape = newShape
        orientationIndex = 0
    }

    /// Turns to the next orientation, wrapping around.
    mutating func rotate() {
        let count = orientations.count
        guard count > 0 else { return }
        orientationIndex = (orientationIndex + 1) % count
    }

    /// The cells the current ship would cover with its corner at `anchor`, or nil if it would leave the board.
    func preview(at anchor: GridPoint) -> [GridPoint]? {
        guard let length = currentLength else { return nil }
        return ShipFootprint.cells(shape: shape, length: length, orientation: orientationIndex,
                                   anchor: anchor, playableDepth: game.playableDepth)
    }

    /// Places the current ship with its corner at `anchor`. Throws (changing nothing) when it leaves the board
    /// or overlaps another ship. On success the next ship becomes current with its first allowed shape.
    mutating func place(at anchor: GridPoint) throws {
        guard let length = currentLength else { throw GameStateError.tooManyShips }
        guard let cells = preview(at: anchor) else { throw GameStateError.outOfBounds(anchor) }
        var asset = ShipAsset()
        asset.length = length
        asset.shape = shape.rawValue
        var next = game
        try next.placeShip(asset, at: cells)
        game = next
        plans.append(PlacedShipPlan(asset: asset, cells: cells))
        if let upcoming = currentLength {
            shape = ShipShape.shapes(forLength: upcoming)[0]
        }
        orientationIndex = 0
    }

    /// Takes the last ship back. Returns false when nothing is placed.
    @discardableResult
    mutating func undo() -> Bool {
        guard !plans.isEmpty else { return false }
        let remaining = Array(plans.dropLast())
        var rebuilt = GameState(playableDepth: game.playableDepth)
        for plan in remaining {
            try? rebuilt.placeShip(plan.asset, at: plan.cells)
        }
        game = rebuilt
        plans = remaining
        shape = shapes[0]
        orientationIndex = 0
        return true
    }

    /// Starts over with no ships placed.
    mutating func reset() {
        self = PlacementModel(playableDepth: game.playableDepth)
    }

    /// A complete random fleet (every footprint, any orientation), as if the player had placed it by hand.
    /// - Parameter random: the dice; pass a seeded one to make the fleet reproducible.
    static func randomized(playableDepth: Int = GRID_CONSTANTS.DEPTH,
                           using random: inout SeededGenerator) -> PlacementModel {
        var model = PlacementModel(playableDepth: playableDepth)
        var scratch = GameState(playableDepth: playableDepth)
        guard (try? AIFleet.placeFleet(on: &scratch, forOpponent: false, using: &random)) != nil else { return model }
        model.game = scratch
        model.plans = scratch.myShips.map { PlacedShipPlan(asset: $0.asset, cells: $0.cells) }
        return model
    }

    /// Cells already covered by a placed ship, for drawing.
    var occupied: Set<GridPoint> { Set(plans.flatMap(\.cells)) }
}
