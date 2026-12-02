//  PlayerProgress.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Pure Swift. What the player has earned so far, kept on the device. Friend invites unlock on the first solo
//  victory (SOFT-019, DECISIONS D-05) and stay unlocked.

import Foundation

/** Progress that survives launches.
    - `friendInvitesUnlocked` flips to true on the first solo victory and never goes back, even if a later match is lost.
*/
nonisolated struct PlayerProgress: Codable, Equatable {
    private(set) var soloWins = 0
    private(set) var soloLosses = 0
    private(set) var friendInvitesUnlocked = false

    /// Records one finished solo match. Returns true when this match unlocked friend invites.
    @discardableResult
    mutating func recordSoloResult(_ outcome: MatchRecord.Outcome) -> Bool {
        switch outcome {
        case .win:
            soloWins += 1
            if !friendInvitesUnlocked {
                friendInvitesUnlocked = true
                return true
            }
        case .loss:
            soloLosses += 1
        }
        return false
    }
}

/** Reads and writes PlayerProgress as JSON.
*/
nonisolated struct PlayerProgressStore {
    let url: URL

    // <Application Support>/Astroship/progress.json
    static var standard: PlayerProgressStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return PlayerProgressStore(url: base.appendingPathComponent("Astroship/progress.json"))
    }

    /// Fresh progress when no file exists yet. A file that exists but cannot be read throws.
    func load() throws -> PlayerProgress {
        guard FileManager.default.fileExists(atPath: url.path) else { return PlayerProgress() }
        return try JSONDecoder().decode(PlayerProgress.self, from: Data(contentsOf: url))
    }

    /// Writes the progress atomically.
    func save(_ progress: PlayerProgress) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(progress).write(to: url, options: .atomic)
    }

    /// Loads, records one result, saves, and returns the new progress plus whether invites were just unlocked.
    func record(_ outcome: MatchRecord.Outcome) throws -> (progress: PlayerProgress, justUnlocked: Bool) {
        var progress = try load()
        let unlocked = progress.recordSoloResult(outcome)
        try save(progress)
        return (progress, unlocked)
    }
}
