//  MatchRecordTests.swift
//
//  SOFT-021: solo results are recorded as MatchRecord history (strategy, skill level, outcome, shot count).

import XCTest
@testable import Astroship_Apple_Apps

final class MatchRecordTests: XCTestCase {

    private func record(_ outcome: MatchRecord.Outcome = .win, shots: Int = 40) -> MatchRecord {
        MatchRecord(strategy: "CrissCross", skillLevel: 5, outcome: outcome, shotCount: shots)
    }

    private func temporaryStore() -> MatchHistoryStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("astroship-tests-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return MatchHistoryStore(url: dir.appendingPathComponent("nested/history.json"))
    }

    func testRecordCarriesTheFourFieldsThePRDNames() {
        let r = record(.loss, shots: 61)
        XCTAssertEqual(r.strategy, "CrissCross")
        XCTAssertEqual(r.skillLevel, 5)
        XCTAssertEqual(r.outcome, .loss)
        XCTAssertEqual(r.shotCount, 61)
    }

    func testWinAndLossCounts() {
        var history = MatchHistory()
        history.add(record(.win)); history.add(record(.win)); history.add(record(.loss))
        XCTAssertEqual(history.wins, 2)
        XCTAssertEqual(history.losses, 1)
    }

    func testHistoryIsCappedAndKeepsTheNewest() {
        var history = MatchHistory()
        for shots in 0 ..< (MatchHistory.maxRecords + 25) { history.add(record(shots: shots)) }
        XCTAssertEqual(history.records.count, MatchHistory.maxRecords)
        XCTAssertEqual(history.records.first?.shotCount, 25)
        XCTAssertEqual(history.records.last?.shotCount, MatchHistory.maxRecords + 24)
    }

    func testMissingFileLoadsAsEmptyHistory() throws {
        XCTAssertEqual(try temporaryStore().load(), MatchHistory())
    }

    func testAppendSurvivesAReload() throws {
        let store = temporaryStore()
        let first = record(.win, shots: 33)
        try store.append(first)
        try store.append(record(.loss, shots: 50))
        let loaded = try store.load()
        XCTAssertEqual(loaded.records.count, 2)
        XCTAssertEqual(loaded.records.first, first)
    }

    func testCorruptFileThrowsInsteadOfBeingReplacedByAnEmptyHistory() throws {
        let store = temporaryStore()
        try FileManager.default.createDirectory(at: store.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.url)
        XCTAssertThrowsError(try store.load())
        XCTAssertThrowsError(try store.append(record()), "append must not overwrite a file it cannot read")
        XCTAssertEqual(try Data(contentsOf: store.url), Data("not json".utf8))
    }
}
