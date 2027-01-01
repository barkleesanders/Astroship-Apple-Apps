//  EmberShipSkin.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-22
//  For support email dev@astroship.store
//
//  The Ember ship skin: the 21 sprites sliced from ShipSkins/Ember/ (already in
//  Assets.xcassets as ember-ship-01 ... ember-ship-21) drawn over a ship's cells.
//  The sprites are the 7 fleet ships in three hull finishes, smallest to largest:
//  dark hulls (01-07) for an untouched ship, white-hot hulls (08-14) once it has
//  taken a hit, and grey hulls (15-21) once it is sunk. The sprite is decoration
//  only: the cell shapes, text labels and VoiceOver labels in BoardView still
//  carry the game state, so colour is never the only signal (INTE-003).

import SwiftUI

/** Which Ember sprite a ship wears, and how it is fitted over the ship's cells. */
nonisolated enum EmberShipSkin {

    /** The three hull finishes in the Ember sprite set, in sprite-number order. */
    enum Finish: Int, CaseIterable {
        case intact = 0   // ember-ship-01 ... 07, dark hull
        case damaged = 1  // ember-ship-08 ... 14, white-hot hull
        case sunk = 2     // ember-ship-15 ... 21, grey hull
    }

    /// The finish for a ship: sunk beats damaged, damaged beats intact.
    static func finish(for ship: PlacedShip) -> Finish {
        if ship.isSunk { return .sunk }
        return ship.hits.isEmpty ? .intact : .damaged
    }

    /// The asset-catalog name of the sprite for the ship at `rank` in the fleet
    /// (0 = smallest, matching FleetSpec.lengths order and the sprite numbering
    /// in ShipSkins/README.md). Ranks outside the 7-ship fleet clamp to the ends.
    static func assetName(rank: Int, finish: Finish) -> String {
        let clamped = min(max(rank, 0), FleetSpec.lengths.count - 1)
        let number = finish.rawValue * FleetSpec.lengths.count + clamped + 1
        return String(format: "ember-ship-%02d", number)
    }

    /// The rank of each ship in `ships`, smallest first. Ships of equal length
    /// keep their fleet order, so the two length-2 ships get different sprites.
    static func ranks(of ships: [PlacedShip]) -> [Int] {
        let order = ships.indices.sorted { lhs, rhs in
            ships[lhs].asset.length == ships[rhs].asset.length
                ? lhs < rhs
                : ships[lhs].asset.length < ships[rhs].asset.length
        }
        var ranks = [Int](repeating: 0, count: ships.count)
        for (rank, index) in order.enumerated() { ranks[index] = rank }
        return ranks
    }

    /// The cells on `layer` that a sprite really covers, so the board may drop their outline. A sprite is one
    /// straight hull: it covers a ship whose cells fill their bounding box. T, X and Y ships leave gaps in the
    /// box, so all their cells keep the outline and the player still sees exactly where the ship is (INTE-003).
    static func coveredCells(of ships: [PlacedShip], layer: Int) -> Set<GridPoint> {
        var covered: Set<GridPoint> = []
        for ship in ships {
            let cells = Set(ship.cells.filter { $0.z == layer })
            guard let minX = cells.map(\.x).min(), let maxX = cells.map(\.x).max(),
                  let minY = cells.map(\.y).min(), let maxY = cells.map(\.y).max() else { continue }
            if cells.count == (maxX - minX + 1) * (maxY - minY + 1) { covered.formUnion(cells) }
        }
        return covered
    }
}

/** One Ember sprite stretched over the bounding box of a ship's cells on one layer. */
struct EmberShipSprite: View {
    let ship: PlacedShip
    // The ship's rank in its fleet, 0 = smallest (see EmberShipSkin.ranks(of:)).
    let rank: Int
    // Which board layer is being drawn; only the ship's cells on it count.
    let layer: Int
    // Side of one square cell, in points, and the gap between cells.
    let cell: CGFloat
    let spacing: CGFloat

    var body: some View {
        let cells = ship.cells.filter { $0.z == layer }
        if let box = boundingBox(of: cells) {
            let vertical = box.height > box.width
            Image(EmberShipSkin.assetName(rank: rank, finish: EmberShipSkin.finish(for: ship)))
                .resizable()
                .scaledToFit()
                // Sprites point left (nose at the left, engines at the right). A
                // ship running down the board is the same sprite turned a quarter
                // turn clockwise, so the nose points up.
                .frame(width: vertical ? box.height : box.width,
                       height: vertical ? box.width : box.height)
                .rotationEffect(.degrees(vertical ? 90 : 0))
                .frame(width: box.width, height: box.height)
                .position(x: box.midX, y: box.midY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // The rectangle covering `cells` in board coordinates, or nil when the ship
    // has no cells on this layer.
    private func boundingBox(of cells: [GridPoint]) -> CGRect? {
        guard let minX = cells.map(\.x).min(), let maxX = cells.map(\.x).max(),
              let minY = cells.map(\.y).min(), let maxY = cells.map(\.y).max() else { return nil }
        let pitch = cell + spacing
        return CGRect(x: CGFloat(minX) * pitch,
                      y: CGFloat(minY) * pitch,
                      width: CGFloat(maxX - minX) * pitch + cell,
                      height: CGFloat(maxY - minY) * pitch + cell)
    }
}
