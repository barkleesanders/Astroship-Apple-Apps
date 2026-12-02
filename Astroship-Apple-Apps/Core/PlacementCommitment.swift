//  PlacementCommitment.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Pure Swift. The hash commitment of the online hidden-information protocol (SOFT-003, INTE-012, DECISIONS D-02).
//  Before the first shot each player sends SHA-256(placement + nonce). During the match only the owner of a grid
//  answers shots on it. At the end both placements are revealed and checked against the commitment and against
//  every answer given, so a player who lied about a hit or moved a ship is caught.

import CryptoKit
import Foundation

/** PlacementCommitment is the SHA-256 commitment of the online hidden-information protocol: make it, reveal it, and verify the reveal against every answer given. */
nonisolated enum PlacementCommitment {

    /// A fresh secret: 16 random bytes as 32 lowercase hex characters. Without it a commitment to one of the
    /// few billion plausible fleets could simply be guessed.
    static func makeNonce<G: RandomNumberGenerator>(using generator: inout G) -> String {
        (0 ..< 16).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max, using: &generator)) }.joined()
    }

    /// The canonical text of a fleet: ships sorted, each with its length, shape and sorted cells. The same fleet
    /// always gives the same text, whatever order the ships were placed in.
    static func canonicalEncoding(of ships: [ShipReveal]) -> String {
        ships
            .map { ship in
                let cells = ship.cells
                    .sorted { ($0.z, $0.y, $0.x) < ($1.z, $1.y, $1.x) }
                    .map { "\($0.x),\($0.y),\($0.z)" }
                    .joined(separator: ";")
                return "\(ship.length):\(ship.shape):\(cells)"
            }
            .sorted()
            .joined(separator: "|")
    }

    /// The 64-character lowercase hex SHA-256 of the fleet and nonce.
    static func commitment(of ships: [ShipReveal], nonce: String) -> String {
        let text = canonicalEncoding(of: ships) + "#" + nonce
        return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// The reveal form of a fleet that was placed on a GameState.
    static func reveal(of ships: [PlacedShip]) -> [ShipReveal] {
        ships.map { ShipReveal(length: $0.asset.length, shape: $0.asset.shape, cells: $0.cells) }
    }

    // Why a revealed fleet was rejected.
    enum Violation: Error, Equatable, LocalizedError {
        case commitmentMismatch
        case illegalFleet(String)
        case answerContradictsFleet(GridPoint)
        case defeatedFlagWrong

        var errorDescription: String? {
            switch self {
            case .commitmentMismatch:
                "The revealed fleet does not match the commitment sent before the match."
            case let .illegalFleet(reason):
                "The revealed fleet breaks the rules: \(reason)"
            case let .answerContradictsFleet(point):
                "The answer given for \(CellState.spoken(point)) contradicts the revealed fleet."
            case .defeatedFlagWrong:
                "The defeated flag does not match the revealed fleet."
            }
        }
    }

    // One shot as it was answered during the match.
    struct AnsweredShot: Equatable {
        var point: GridPoint
        var outcome: ShotOutcome
        var defeated: Bool
    }

    /// Checks a revealed fleet three ways: it hashes to the commitment, it is a legal fleet (seven ships, lengths
    /// 2 5, allowed footprints, in bounds, no overlap), and replaying every shot against it gives the answers
    /// that were claimed. Returns nil when everything holds, else the first violation.
    static func verify(ships: [ShipReveal],
                       nonce: String,
                       against commitment: String,
                       answers: [AnsweredShot],
                       playableDepth: Int = GRID_CONSTANTS.DEPTH) -> Violation? {
        guard Self.commitment(of: ships, nonce: nonce) == commitment else { return .commitmentMismatch }

        var game = GameState(playableDepth: playableDepth)
        for ship in ships {
            var asset = ShipAsset()
            asset.length = ship.length
            asset.shape = ship.shape
            do {
                try game.placeShip(asset, at: ship.cells)
            } catch {
                return .illegalFleet(error.localizedDescription)
            }
        }
        guard ships.map(\.length).sorted() == FleetSpec.lengths.sorted() else {
            return .illegalFleet("a fleet is exactly \(FleetSpec.lengths.count) ships of lengths \(FleetSpec.lengths).")
        }
        // Each ship's cells must be one of the footprints for its length, anywhere on the board.
        for ship in ships {
            guard let shape = ShipShape(rawValue: ship.shape), isFootprint(ship.cells, shape: shape, length: ship.length) else {
                return .illegalFleet("a ship of length \(ship.length) is not an I, T, X or Y footprint.")
            }
        }

        var hits: Set<GridPoint> = []
        for answer in answers {
            guard let ship = ships.first(where: { $0.cells.contains(answer.point) }) else {
                if answer.outcome != .miss { return .answerContradictsFleet(answer.point) }
                if answer.defeated { return .defeatedFlagWrong }
                continue
            }
            hits.insert(answer.point)
            let sunk = ship.cells.allSatisfy(hits.contains)
            let expected: ShotOutcome = sunk ? .sunk : .hit
            if answer.outcome != expected { return .answerContradictsFleet(answer.point) }
            let allSunk = ships.allSatisfy { $0.cells.allSatisfy(hits.contains) }
            if answer.defeated != allSunk { return .defeatedFlagWrong }
        }
        return nil
    }

    // True when `cells` is some rotation or reflection of the canonical shape, anywhere on the board.
    private static func isFootprint(_ cells: [GridPoint], shape: ShipShape, length: Int) -> Bool {
        let minX = cells.map(\.x).min() ?? 0, minY = cells.map(\.y).min() ?? 0, minZ = cells.map(\.z).min() ?? 0
        let moved = cells
            .map { GridPoint(x: $0.x - minX, y: $0.y - minY, z: $0.z - minZ) }
            .sorted { ($0.z, $0.y, $0.x) < ($1.z, $1.y, $1.x) }
        return ShipFootprint.orientations(of: shape, length: length).contains(moved)
    }
}
