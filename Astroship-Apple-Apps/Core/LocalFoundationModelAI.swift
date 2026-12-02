//  LocalFoundationModelAI.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  The on-device Apple Foundation Model opponent (SOFT-004, SOFT-016). It conforms to the same GameAI protocol
//  as CrissCrossAI and is a drop-in replacement for it. No server is involved (SOFT-017).
//
//  - The model sees only what a human sees (hits, misses, sunk ships), never a hidden ship (SOFT-012).
//  - Whatever the model answers is checked: a shot that is not on an unknown playable cell is thrown away.
//  - When the model is not available (device not eligible, Apple Intelligence off, model still downloading,
//    SDK without the framework) or its answer is unusable, the opponent plays one CrissCross shot instead.
//    The fallback is what the unit tests exercise; the model call itself needs a device with the model.

import Foundation
// tvOS has no Foundation Models framework in its SDK: there the opponent is always the CrissCross fallback.
#if canImport(FoundationModels) && !os(tvOS)
import FoundationModels
#endif

/** Something that can answer a prompt with text: the system model on a device, or a fake in a test.
*/
nonisolated protocol ShotSuggesting: Sendable {
    // True when the model can answer right now.
    var isAvailable: Bool { get }
    /// The model's raw answer to a prompt.
    func suggest(prompt: String) async throws -> String
}

/** The system language model. Unavailable (and never called) when the framework is missing from the SDK.
*/
nonisolated struct SystemModelSuggester: ShotSuggesting {
    var isAvailable: Bool {
        #if canImport(FoundationModels) && !os(tvOS)
        return SystemLanguageModel.default.availability == .available
        #else
        return false
        #endif
    }

    /// Asks the system model for one cell. Throws when the framework is missing from the SDK.
    func suggest(prompt: String) async throws -> String {
        #if canImport(FoundationModels) && !os(tvOS)
        let session = LanguageModelSession(
            instructions: "You play a 3D Battleship game. Answer with exactly one cell as three integers: x,y,z. Nothing else."
        )
        return try await session.respond(to: prompt).content
        #else
        throw LocalModelError.frameworkMissing
        #endif
    }

    enum LocalModelError: Error {
        case frameworkMissing
    }
}

/** LocalFoundationModelAI, the on-device model opponent.
    - `nextShot` (synchronous) always plays the CrissCross fallback; `chooseShot` (async) asks the model first.
*/
nonisolated struct LocalFoundationModelAI: GameAI {
    let name = "LocalFoundationModel"
    let suggester: any ShotSuggesting
    private let fallback = CrissCrossAI()

    init(suggester: any ShotSuggesting = SystemModelSuggester()) {
        self.suggester = suggester
    }

    /// The synchronous shot: always the CrissCross fallback.
    func nextShot(on game: GameState,
                  firingAt side: Side,
                  using random: inout SeededGenerator) -> GridPoint {
        fallback.nextShot(on: game, firingAt: side, using: &random)
    }

    /// The shot the model proposes when it is available and legal; otherwise the CrissCross fallback.
    func chooseShot(on game: GameState,
                    firingAt side: Side,
                    using random: inout SeededGenerator) async -> GridPoint {
        guard suggester.isAvailable else {
            return fallback.nextShot(on: game, firingAt: side, using: &random)
        }
        do {
            let answer = try await suggester.suggest(prompt: Self.prompt(for: game, firingAt: side))
            if let point = Self.parse(answer),
               isUnknown(point, on: grid(of: game, side), depth: game.playableDepth) {
                return point
            }
        } catch {
            // Fall through: any model failure is a CrissCross shot, never a lost turn.
        }
        return fallback.nextShot(on: game, firingAt: side, using: &random)
    }

    /// The first three integers in the model's answer, as a point. Nil when there are fewer than three.
    static func parse(_ answer: String) -> GridPoint? {
        let numbers = answer.split(whereSeparator: { !($0.isNumber || $0 == "-") }).compactMap { Int($0) }
        guard numbers.count >= 3 else { return nil }
        return GridPoint(x: numbers[0], y: numbers[1], z: numbers[2])
    }

    /// Describes the board as the player would see it: hits that are not sunk, misses, sunk ships. Nothing hidden.
    static func prompt(for game: GameState, firingAt side: Side) -> String {
        let board = grid(of: game, side)
        var hits: [String] = [], misses: [String] = []
        for z in 0 ..< game.playableDepth {
            for y in 0 ..< GRID_CONSTANTS.HEIGHT {
                for x in 0 ..< GRID_CONSTANTS.WIDTH {
                    switch board[z][y][x] {
                    case .hit: hits.append("\(x),\(y),\(z)")
                    case .miss: misses.append("\(x),\(y),\(z)")
                    default: break
                    }
                }
            }
        }
        let sunk = ships(of: game, side).filter(\.isSunk).count
        return """
        Board is \(GRID_CONSTANTS.WIDTH) wide (x 0-\(GRID_CONSTANTS.WIDTH - 1)), \(GRID_CONSTANTS.HEIGHT) tall (y 0-\(GRID_CONSTANTS.HEIGHT - 1)), \
        \(game.playableDepth) layers (z 0-\(game.playableDepth - 1)).
        Ships sunk so far: \(sunk) of \(GRID_CONSTANTS.MAX_NUMBER_OF_SHIPS).
        Hits: \(hits.isEmpty ? "none" : hits.joined(separator: " ")).
        Misses: \(misses.isEmpty ? "none" : misses.joined(separator: " ")).
        Pick the best next cell to fire at that is not listed above.
        """
    }
}
