//  SoloMatchSnapshot.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Pure Swift. Everything needed to resume a solo match after the app is terminated (ELEC-010): the rules state,
//  the setup, the AI's dice and the shot count. It is written after every move and removed when the match ends.

import Foundation

/** A solo match frozen in time.
    - `version` lets a future build refuse (and discard) a snapshot it cannot read.
    - The AI's random generator is part of the snapshot, so a resumed match continues shot for shot as it would have.
*/
nonisolated struct SoloMatchSnapshot: Codable, Equatable {
    static let currentVersion = 1

    var version = SoloMatchSnapshot.currentVersion
    var settings: SoloSettings
    var game: GameState
    var random: SeededGenerator
    var playerShots: Int
}

/** Reads and writes the single in-progress match as JSON.
*/
nonisolated struct SoloMatchStore {
    let url: URL

    // <Application Support>/Astroship/solo-match.json
    static var standard: SoloMatchStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return SoloMatchStore(url: base.appendingPathComponent("Astroship/solo-match.json"))
    }

    /// Nil when there is no saved match. A file that exists but cannot be read (corrupt, or from a newer version)
    /// is deleted and reported as no match, because a match that cannot be resumed must not block a new one.
    func load() -> SoloMatchSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        guard let snapshot = try? JSONDecoder().decode(SoloMatchSnapshot.self, from: data),
              snapshot.version == SoloMatchSnapshot.currentVersion else {
            clear()
            return nil
        }
        return snapshot
    }

    /// Writes the snapshot atomically, so a crash mid-write never leaves half a file.
    func save(_ snapshot: SoloMatchSnapshot) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
    }

    /// Deletes the saved match, for example when it has finished.
    func clear() {
        try? FileManager.default.removeItem(at: url)
    }
}
