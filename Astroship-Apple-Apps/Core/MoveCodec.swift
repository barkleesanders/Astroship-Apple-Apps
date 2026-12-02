//  MoveCodec.swift
//
//  Created by Blaze Sanders on 2026-11-06
//  For support email dev@astroship.store at Sol-X LLC
//
//  Minimal versioned wire format for Game Center multiplayer (v2026.1).
//  Pure Swift — no SwiftUI, no GameKit, no SwiftData — so it can be
//  unit-tested without a device and reused by a future transport
//  (SYSA-005 FastAPI, v2028.0) without touching the game rules.
//
//  How it fits together:
//  - GameSession encodes a message with MoveCodec.encode(_:)
//    and hands the Data to MatchMaking.shared.send(_:).
//  - MatchMaking delivers the peer's Data to
//    GameSession via MatchMaking.shared.onDataReceived.
//  - GameSession decodes with MoveCodec.decode(_:), which
//    REJECTS anything it cannot validate. Never trust a peer:
//    a remote player must not be able to win by sending a
//    forged move, an out-of-bounds shot, or a future version.

import Foundation

/** One Astroship move, as sent over the wire.
    v1 kinds only. Add new cases in a new protocol version,
    never by changing what an existing case means.
*/
nonisolated enum AstroshipMessage: Codable, Equatable {
    // Connectivity check. No game effect.
    case ping
    // A shot at a grid cell. `x` is the column, `y` is the row,
    // `z` is the depth layer (0..<DEPTH), all zero-based.
    // Validated against GRID_CONSTANTS on decode.
    case shot(x: Int, y: Int, z: Int)
    // The sender concedes the match.
    case surrender
    // Protocol version 2 (the online hidden-information protocol, DECISIONS D-02).
    // Sent once, before the first shot: the SHA-256 (64 lowercase hex characters) of the sender's placement and
    // a secret nonce. It fixes the fleet, so the sender cannot move a ship after seeing a shot.
    case commit(String)
    // The grid owner's answer to a shot. Only the owner of a grid ever answers for it.
    // `defeated` is true when this shot sank the owner's last ship.
    case shotResult(x: Int, y: Int, z: Int, outcome: ShotOutcome, defeated: Bool)
    // Sent when the match ends: the placement and the nonce behind the earlier commitment, so the other side
    // can check that every answer given during the match was true.
    case reveal(ships: [ShipReveal], nonce: String)

    // True for the kinds that only exist from protocol version 2.
    var requiresVersion2: Bool {
        switch self {
        case .commit, .shotResult, .reveal: true
        case .ping, .shot, .surrender: false
        }
    }

    // Human-readable label for the lobby debug log.
    var label: String {
        switch self {
        case .ping:
            "ping"
        case let .shot(x, y, z):
            "shot (\(x), \(y), \(z))"
        case .surrender:
            "surrender"
        case .commit:
            "commit"
        case let .shotResult(x, y, z, outcome, defeated):
            "result (\(x), \(y), \(z)) \(outcome.rawValue)\(defeated ? ", defeated" : "")"
        case .reveal:
            "reveal"
        }
    }
}

/** What a shot did, as the grid owner reports it.
*/
nonisolated enum ShotOutcome: String, Codable, Equatable {
    case miss
    case hit
    case sunk
}

/** One ship of a revealed placement.
*/
nonisolated struct ShipReveal: Codable, Equatable {
    var length: Int
    var shape: String
    var cells: [GridPoint]
}

/** Versioned envelope. The version is checked before the
    message is trusted, so a future client cannot silently
    change what an old client understands.
*/
nonisolated struct AstroshipEnvelope: Codable {
    let version: Int
    let message: AstroshipMessage
}

/** MoveCodec encodes and decodes the versioned wire format, and rejects anything it cannot validate. */
nonisolated enum MoveCodec {
    // Current wire protocol version. Bump only when the
    // meaning of a message changes or a kind is added.
    static let protocolVersion = 2
    // Versions this build still understands. Version 1 only carries ping, shot and surrender.
    static let supportedVersions = 1 ... protocolVersion
    // Ceiling for a revealed fleet: 7 ships of at most 5 cells.
    static let maxRevealedCells = GRID_CONSTANTS.MAX_NUMBER_OF_SHIPS * SHIP_CONSTANTS.MAX_SHIP_LENGTH
    // A SHA-256 is 64 hex characters; a nonce is 16 to 64 hex characters.
    static let nonceLengths = 16 ... 64

    /// Encodes a message in the current protocol version.
    static func encode(_ message: AstroshipMessage) throws -> Data {
        let envelope = AstroshipEnvelope(version: protocolVersion, message: message)
        return try JSONEncoder().encode(envelope)
    }

    /// Decodes and validates. Throws instead of returning a
    /// partially trusted message — callers must not apply
    /// a move that fails here.
    static func decode(_ data: Data) throws -> AstroshipMessage {
        let envelope = try JSONDecoder().decode(AstroshipEnvelope.self, from: data)

        guard supportedVersions.contains(envelope.version) else {
            throw MoveCodecError.unsupportedVersion(envelope.version)
        }
        // A version 1 sender cannot send version 2 kinds; seeing one means the envelope is lying about its version.
        guard envelope.version >= 2 || !envelope.message.requiresVersion2 else {
            throw MoveCodecError.unsupportedVersion(envelope.version)
        }

        // Merge fix (2026-11-06): the z-axis commit changed shot to
        // three coordinates but left this decode binding two — so `z`
        // was undefined here — and checked DEPTH against `y` instead
        // of `z`. Both are fixed: bind all three, validate z against
        // DEPTH, and only then trust the shot.
        if case let .shot(x, y, z) = envelope.message {
            guard (0..<GRID_CONSTANTS.WIDTH).contains(x),
                  (0..<GRID_CONSTANTS.HEIGHT).contains(y),
                  (0..<GRID_CONSTANTS.DEPTH).contains(z) else {
                throw MoveCodecError.outOfBounds(x: x, y: y, z: z)
            }
        }

        try validateVersion2(envelope.message)
        return envelope.message
    }

    // Bounds checks for the version 2 kinds, so a peer cannot send a forged result, a giant fleet or a bad hash.
    private static func validateVersion2(_ message: AstroshipMessage) throws {
        switch message {
        case let .commit(hash):
            guard isHex(hash, lengths: 64 ... 64) else { throw MoveCodecError.malformed("commitment is not a SHA-256") }
        case let .shotResult(x, y, z, _, _):
            guard (0..<GRID_CONSTANTS.WIDTH).contains(x),
                  (0..<GRID_CONSTANTS.HEIGHT).contains(y),
                  (0..<GRID_CONSTANTS.DEPTH).contains(z) else {
                throw MoveCodecError.outOfBounds(x: x, y: y, z: z)
            }
        case let .reveal(ships, nonce):
            guard isHex(nonce, lengths: nonceLengths) else { throw MoveCodecError.malformed("nonce is not hex") }
            guard ships.count <= GRID_CONSTANTS.MAX_NUMBER_OF_SHIPS,
                  ships.reduce(0, { $0 + $1.cells.count }) <= maxRevealedCells else {
                throw MoveCodecError.malformed("revealed fleet is too large")
            }
            for ship in ships {
                guard ship.shape.count <= 1, ship.cells.allSatisfy(\.isInBounds) else {
                    throw MoveCodecError.malformed("revealed ship is off the board")
                }
            }
        case .ping, .shot, .surrender:
            break
        }
    }

    private static func isHex(_ text: String, lengths: ClosedRange<Int>) -> Bool {
        lengths.contains(text.count) && text.allSatisfy { $0.isHexDigit && !$0.isUppercase }
    }

    enum MoveCodecError: Error, LocalizedError {
        case unsupportedVersion(Int)
        case outOfBounds(x: Int, y: Int, z:Int)
        case malformed(String)

        var errorDescription: String? {
            switch self {
            case let .malformed(reason):
                "Malformed move: \(reason)."
            case let .unsupportedVersion(version):
                "Unsupported move version \(version) (expected \(MoveCodec.protocolVersion))."
            case let .outOfBounds(x, y, z):
                "Shot (\(x), \(y), \(z)) is outside the \(GRID_CONSTANTS.WIDTH)x\(GRID_CONSTANTS.HEIGHT)x\(GRID_CONSTANTS.DEPTH) board."
            }
        }
    }
}
