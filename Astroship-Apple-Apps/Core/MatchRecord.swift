//  MatchRecord.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Pure Swift. Solo match history (SOFT-021): one MatchRecord per finished solo match
//  (AI strategy, skill level, outcome, shot count), kept so test data is preserved for audit (SOFT-005).
//  ASSUMED: stored as a small JSON file. The architecture doc names SwiftData for history; this value type
//  can move into a SwiftData @Model without changing its fields.

import Foundation

nonisolated struct MatchRecord: Codable, Equatable, Identifiable {
    enum Outcome: String, Codable, Equatable {
        case win
        case loss
    }

    var id = UUID()
    var date = Date()
    /// `AIStrategy.rawValue` of the opponent.
    var strategy: String
    var skillLevel: Int
    /// From the player's point of view.
    var outcome: Outcome
    /// Shots the player fired in the match.
    var shotCount: Int
}

/// The list of finished matches, newest last. Capped so a file can never grow without bound.
nonisolated struct MatchHistory: Codable, Equatable {
    /// Ceiling: a match is at most 560 shots (14x10x4 cells), so 500 matches is well under 1 MB of JSON.
    static let maxRecords = 500

    private(set) var records: [MatchRecord] = []

    init(records: [MatchRecord] = []) {
        self.records = Array(records.suffix(Self.maxRecords))
    }

    mutating func add(_ record: MatchRecord) {
        records.append(record)
        if records.count > Self.maxRecords {
            records.removeFirst(records.count - Self.maxRecords)
        }
    }

    var wins: Int { records.filter { $0.outcome == .win }.count }
    var losses: Int { records.filter { $0.outcome == .loss }.count }
}

/// Reads and writes a MatchHistory as JSON.
nonisolated struct MatchHistoryStore {
    let url: URL

    /// <Application Support>/Astroship/match-history.json
    static var standard: MatchHistoryStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return MatchHistoryStore(url: base.appendingPathComponent("Astroship/match-history.json"))
    }

    /// An empty history when the file does not exist yet. A file that exists but cannot be read throws,
    /// so a corrupt file is reported instead of silently replaced by an empty history.
    func load() throws -> MatchHistory {
        guard FileManager.default.fileExists(atPath: url.path) else { return MatchHistory() }
        return try JSONDecoder().decode(MatchHistory.self, from: Data(contentsOf: url))
    }

    func save(_ history: MatchHistory) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(history).write(to: url, options: .atomic)
    }

    /// Loads, appends one record, saves.
    func append(_ record: MatchRecord) throws {
        var history = try load()
        history.add(record)
        try save(history)
    }
}
