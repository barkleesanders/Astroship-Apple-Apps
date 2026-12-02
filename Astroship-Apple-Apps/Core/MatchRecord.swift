//  MatchRecord.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Pure Swift. Solo match history (SOFT-021): one MatchRecord per finished solo match
//  (AI strategy, skill level, outcome, shot count), kept so test data is preserved for audit (SOFT-005).
//  Each record can carry a user comment, and the history can be seeded with deterministic historical test data.
//  ASSUMED: stored as a small JSON file. The architecture doc names SwiftData for history; this value type
//  can move into a SwiftData @Model without changing its fields.

import Foundation

/** One finished solo match.
    - `playerShipCells` is where the human's ships stood, which AiCarey and AiBlaze learn from (SOFT-018).
    - `comment` is the user's note for audit (SOFT-005); nil until one is written.
*/
nonisolated struct MatchRecord: Codable, Equatable, Identifiable {
    enum Outcome: String, Codable, Equatable {
        case win
        case loss
    }

    var id = UUID()
    var date = Date()
    // `AIStrategy.rawValue` of the opponent.
    var strategy: String
    var skillLevel: Int
    // From the player's point of view.
    var outcome: Outcome
    // Shots the player fired in the match.
    var shotCount: Int
    // Cells the player's ships occupied. Nil in records written before AiCarey / AiBlaze existed.
    var playerShipCells: [GridPoint]?
    // The player's own note about the match (SOFT-005).
    var comment: String?
}

/** The list of finished matches, newest last. Capped so a file can never grow without bound.
    - Ceiling: a match is at most 560 shots (14x10x4 cells); a fleet is at most 7 x 5 = 35 cells, about 1 KB of
      JSON. 500 records with fleet cells and comments is well under 2 MB.
*/
nonisolated struct MatchHistory: Codable, Equatable {
    static let maxRecords = 500
    // A comment is a short note, not a document.
    static let maxCommentLength = 500

    private(set) var records: [MatchRecord] = []

    init(records: [MatchRecord] = []) {
        self.records = Array(records.suffix(Self.maxRecords))
    }

    /// Appends a record, dropping the oldest past `maxRecords`.
    mutating func add(_ record: MatchRecord) {
        records.append(record)
        if records.count > Self.maxRecords {
            records.removeFirst(records.count - Self.maxRecords)
        }
    }

    /// Sets (or, with nil or blank text, clears) the comment on one record. Returns false for an unknown id.
    @discardableResult
    mutating func setComment(_ text: String?, for id: MatchRecord.ID) -> Bool {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return false }
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        records[index].comment = trimmed.isEmpty ? nil : String(trimmed.prefix(Self.maxCommentLength))
        return true
    }

    var wins: Int { records.filter { $0.outcome == .win }.count }
    var losses: Int { records.filter { $0.outcome == .loss }.count }
}

/** Deterministic historical test data (SOFT-005).
    - The same seed always makes the same records, so a failure found against the data can be reproduced
      during qualification, and the data can be loaded into a development build to exercise the history screen.
*/
nonisolated enum HistoricalTestData {
    /// Builds `count` finished matches with plausible fleets, outcomes and shot counts.
    static func records(count: Int = 24, seed: UInt64 = 2026_12_01) -> [MatchRecord] {
        var random = SeededGenerator(seed: seed)
        let strategies = [AIStrategy.dumbScan, .crissCross, .aiCarey, .aiBlaze]
        let epoch = Date(timeIntervalSince1970: 1_796_000_000)
        return (0 ..< max(0, count)).map { index in
            var game = GameState()
            try? AIFleet.placeFleet(on: &game, forOpponent: false, using: &random)
            let strategy = strategies[index % strategies.count]
            let win = Int.random(in: 0 ..< 3, using: &random) != 0
            return MatchRecord(
                id: UUID(uuid: UUID_BYTES(seeded: &random)),
                date: epoch.addingTimeInterval(Double(index) * 3600),
                strategy: strategy.rawValue,
                skillLevel: Int.random(in: 1 ... 10, using: &random),
                outcome: win ? .win : .loss,
                shotCount: Int.random(in: 40 ... 200, using: &random),
                playerShipCells: game.myShips.flatMap(\.cells),
                comment: index % 6 == 0 ? "Historical test match \(index)" : nil
            )
        }
    }

    // 16 random bytes from the seeded generator, so fixture ids are stable between runs.
    private static func UUID_BYTES(seeded random: inout SeededGenerator) -> uuid_t {
        let a = random.next(), b = random.next()
        return (UInt8(truncatingIfNeeded: a), UInt8(truncatingIfNeeded: a >> 8), UInt8(truncatingIfNeeded: a >> 16),
                UInt8(truncatingIfNeeded: a >> 24), UInt8(truncatingIfNeeded: a >> 32), UInt8(truncatingIfNeeded: a >> 40),
                UInt8(truncatingIfNeeded: a >> 48), UInt8(truncatingIfNeeded: a >> 56),
                UInt8(truncatingIfNeeded: b), UInt8(truncatingIfNeeded: b >> 8), UInt8(truncatingIfNeeded: b >> 16),
                UInt8(truncatingIfNeeded: b >> 24), UInt8(truncatingIfNeeded: b >> 32), UInt8(truncatingIfNeeded: b >> 40),
                UInt8(truncatingIfNeeded: b >> 48), UInt8(truncatingIfNeeded: b >> 56))
    }
}

/** Reads and writes a MatchHistory as JSON.
*/
nonisolated struct MatchHistoryStore {
    let url: URL

    // <Application Support>/Astroship/match-history.json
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

    /// Writes the whole history atomically.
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

    /// Loads, sets one record's comment, saves. Returns false when the record no longer exists.
    @discardableResult
    func setComment(_ text: String?, for id: MatchRecord.ID) throws -> Bool {
        var history = try load()
        guard history.setComment(text, for: id) else { return false }
        try save(history)
        return true
    }
}
