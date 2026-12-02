//  PersonalityAI.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Pure Swift. The two AI personalities of SOFT-018, AiCarey and AiBlaze. They learn from the local match
//  history (SOFT-021): where human players have put their ships before. That is knowledge about the player's
//  habits, never about the current match, so SOFT-012 (no peeking at hidden ships) still holds.
//  DECISIONS D-09 records why the history is stored as JSON instead of the PRD's SQLite file.

import Foundation

/** How often each cell held a human ship in past matches.
    - Built from `MatchRecord.playerShipCells`. A cell nobody ever used has weight 1, so every cell stays possible.
*/
nonisolated struct HistoryHeatmap: Equatable, Sendable {
    private let counts: [GridPoint: Int]

    init(records: [MatchRecord]) {
        var counts: [GridPoint: Int] = [:]
        for record in records {
            for cell in record.playerShipCells ?? [] {
                counts[cell, default: 0] += 1
            }
        }
        self.counts = counts
    }

    // True when there is no history to learn from.
    var isEmpty: Bool { counts.isEmpty }

    /// 1 plus the number of past matches that had a ship on `point`.
    func weight(at point: GridPoint) -> Int {
        1 + (counts[point] ?? 0)
    }
}

// A weighted random pick: each choice is chosen with a chance proportional to its weight.
private nonisolated func weightedPick(_ choices: [GridPoint],
                                      weight: (GridPoint) -> Int,
                                      using random: inout SeededGenerator) -> GridPoint? {
    let total = choices.reduce(0) { $0 + weight($1) }
    guard total > 0 else { return nil }
    var roll = Int.random(in: 0 ..< total, using: &random)
    for choice in choices {
        roll -= weight(choice)
        if roll < 0 { return choice }
    }
    return choices.last
}

/** AiCarey, the careful personality.
    - TARGET: finishes a wounded ship first, like CrissCross.
    - HUNT: on the checkerboard, picks a cell with a chance proportional to how often humans hid a ship there.
    - With no history, plays exactly like a level-10 CrissCross hunt (uniform weights).
*/
nonisolated struct AiCareyAI: GameAI {
    let name = "AiCarey"
    let heatmap: HistoryHeatmap

    /// AiCarey: finish a wounded ship, else a history-weighted pick on the checkerboard.
    func nextShot(on game: GameState,
                  firingAt side: Side,
                  using random: inout SeededGenerator) -> GridPoint {
        let board = grid(of: game, side)
        let depth = game.playableDepth
        let wounded = woundedCandidates(on: board, ships: ships(of: game, side), depth: depth)
        if let shot = wounded.randomElement(using: &random) { return shot }

        let unknown = unknownCells(on: board, depth: depth)
        let checkerboard = unknown.filter { ($0.x + $0.y + $0.z) % 2 == 0 }
        let pool = checkerboard.isEmpty ? unknown : checkerboard
        return weightedPick(pool, weight: heatmap.weight(at:), using: &random) ?? noShotLeft
    }
}

/** AiBlaze, the bold personality.
    - TARGET: finishes a wounded ship first.
    - HUNT: fires at the hottest cell in the history, ignoring the checkerboard. One shot in six is a random
      unknown cell, so it cannot be predicted by always avoiding one spot.
    - With no history every cell is equally hot, so it behaves like a random hunter.
*/
nonisolated struct AiBlazeAI: GameAI {
    let name = "AiBlaze"
    let heatmap: HistoryHeatmap

    /// AiBlaze: finish a wounded ship, else the hottest cell in the history, with a random shot one time in six.
    func nextShot(on game: GameState,
                  firingAt side: Side,
                  using random: inout SeededGenerator) -> GridPoint {
        let board = grid(of: game, side)
        let depth = game.playableDepth
        let wounded = woundedCandidates(on: board, ships: ships(of: game, side), depth: depth)
        if let shot = wounded.randomElement(using: &random) { return shot }

        let unknown = unknownCells(on: board, depth: depth)
        guard !unknown.isEmpty else { return noShotLeft }
        if Int.random(in: 0 ..< 6, using: &random) == 0 {
            return unknown.randomElement(using: &random) ?? noShotLeft
        }
        let hottest = unknown.map { heatmap.weight(at: $0) }.max() ?? 1
        let top = unknown.filter { heatmap.weight(at: $0) == hottest }
        return top.randomElement(using: &random) ?? noShotLeft
    }
}
