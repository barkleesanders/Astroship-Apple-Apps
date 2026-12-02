//  PersistenceTests.swift
//
//  ELEC-010: a match in progress is saved after every move and resumes exactly where it stopped, even after the
//  app is terminated. SOFT-005 / SOFT-021: history with user comments and deterministic historical test data.

import XCTest
@testable import Astroship_Apple_Apps

@MainActor
final class PersistenceTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("astroship-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func file(_ name: String) -> URL { directory.appendingPathComponent(name) }

    // MARK: - ELEC-010

    func testSavedMatchResumesAndPlaysOnExactlyLikeTheOriginal() async throws {
        let store = SoloMatchStore(url: file("solo.json"))
        // Play the original, saving after every change.
        let original = SoloMatch(settings: SoloSettings(), seed: 11, thinkDelay: .zero, onChange: { snapshot in
            if let snapshot { try? store.save(snapshot) }
        })
        original.shuffleFleets()
        original.startBattle()
        original.playerFire(at: GridPoint(x: 0, y: 0, z: 0)); await original.waitForAITurn()
        original.playerFire(at: GridPoint(x: 1, y: 0, z: 0)); await original.waitForAITurn()

        // "Terminate" the app: a new SoloMatch is built only from what is on disk.
        let snapshot = try XCTUnwrap(store.load())
        XCTAssertEqual(snapshot.playerShots, 2)
        let resumed = SoloMatch(settings: SoloSettings(), seed: 999, thinkDelay: .zero, restoring: snapshot)
        XCTAssertEqual(resumed.game, original.game)
        XCTAssertEqual(resumed.playerShots, original.playerShots)

        // Both carry on with the same moves and must stay identical, AI replies included.
        for point in [GridPoint(x: 2, y: 0), GridPoint(x: 3, y: 0), GridPoint(x: 4, y: 0)] {
            original.playerFire(at: point); await original.waitForAITurn()
            resumed.playerFire(at: point); await resumed.waitForAITurn()
            XCTAssertEqual(resumed.game, original.game, "diverged after \(point)")
        }
    }

    func testResumeLetsTheComputerFireWhenTheAppWasKilledOnItsTurn() async throws {
        var random = SeededGenerator(seed: 8)
        var game = GameState()
        try AIFleet.placeFleet(on: &game, forOpponent: false, using: &random)
        try AIFleet.placeFleet(on: &game, forOpponent: true, using: &random)
        try game.beginBattle()
        _ = try game.fire(at: GridPoint(x: 0, y: 0))   // the human fired; it is now the computer's turn
        let match = SoloMatch(thinkDelay: .zero,
                              restoring: SoloMatchSnapshot(settings: SoloSettings(), game: game, random: random, playerShots: 1))
        XCTAssertEqual(match.game.currentTurn, .opponent)
        match.resume()
        await match.waitForAITurn()
        XCTAssertEqual(match.game.currentTurn, .me)
    }

    func testFinishedMatchClearsTheSave() async {
        var snapshots: [SoloMatchSnapshot?] = []
        let match = SoloMatch(seed: 2, thinkDelay: .zero, onChange: { snapshots.append($0) })
        match.shuffleFleets()
        match.startBattle()
        var cell = 0
        while !match.game.isGameOver, cell < 560 {
            let point = GridPoint(x: cell % 14, y: (cell / 14) % 10, z: cell / 140)
            match.playerFire(at: point)
            await match.waitForAITurn()
            cell += 1
        }
        XCTAssertTrue(match.game.isGameOver)
        XCTAssertNil(snapshots.last ?? nil, "the last change of a finished match must be nil (nothing to resume)")
        XCTAssertGreaterThan(snapshots.compactMap { $0 }.count, 10, "a snapshot is taken after every move")
    }

    func testCorruptOrFutureSnapshotsAreDiscardedNotCrashedOn() throws {
        let store = SoloMatchStore(url: file("bad.json"))
        try Data("{not json".utf8).write(to: store.url)
        XCTAssertNil(store.load())
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.url.path), "an unreadable save is removed")

        var future = SoloMatchSnapshot(settings: SoloSettings(), game: GameState(), random: SeededGenerator(seed: 1), playerShots: 0)
        future.version = 99
        try store.save(future)
        XCTAssertNil(store.load())
        XCTAssertNil(SoloMatchStore(url: file("missing.json")).load())
    }

    func testSnapshotRoundTripKeepsEverythingIncludingSettings() throws {
        let store = SoloMatchStore(url: file("s.json"))
        let settings = SoloSettings(skillLevel: 8, opponent: .blaze, only2D: true)
        var game = GameState(playableDepth: 1)
        var random = SeededGenerator(seed: 6)
        try AIFleet.placeFleet(on: &game, forOpponent: false, using: &random)
        let snapshot = SoloMatchSnapshot(settings: settings, game: game, random: random, playerShots: 3)
        try store.save(snapshot)
        XCTAssertEqual(store.load(), snapshot)
        store.clear()
        XCTAssertNil(store.load())
    }

    // MARK: - SOFT-005 / SOFT-021

    func testCommentsAreSavedTrimmedClearedAndBounded() throws {
        let store = MatchHistoryStore(url: file("h.json"))
        let record = MatchRecord(strategy: "CrissCross", skillLevel: 5, outcome: .win, shotCount: 60)
        try store.append(record)
        XCTAssertTrue(try store.setComment("  fog layer looked wrong  ", for: record.id))
        XCTAssertEqual(try store.load().records.first?.comment, "fog layer looked wrong")
        XCTAssertTrue(try store.setComment("   ", for: record.id))
        XCTAssertNil(try store.load().records.first?.comment, "a blank comment clears it")
        XCTAssertTrue(try store.setComment(String(repeating: "x", count: 5000), for: record.id))
        XCTAssertEqual(try store.load().records.first?.comment?.count, MatchHistory.maxCommentLength)
        XCTAssertFalse(try store.setComment("hi", for: UUID()), "an unknown record is reported, not invented")
    }

    func testHistoricalTestDataIsDeterministicAndPlausible() {
        let a = HistoricalTestData.records(count: 24)
        XCTAssertEqual(a, HistoricalTestData.records(count: 24))
        XCTAssertNotEqual(a, HistoricalTestData.records(count: 24, seed: 7))
        XCTAssertEqual(a.count, 24)
        XCTAssertEqual(Set(a.map(\.id)).count, 24, "ids are unique")
        XCTAssertTrue(a.allSatisfy { ($0.playerShipCells?.count ?? 0) == FleetSpec.lengths.reduce(0, +) })
        XCTAssertTrue(a.allSatisfy { (1 ... 10).contains($0.skillLevel) && $0.shotCount > 0 })
        XCTAssertGreaterThan(a.compactMap(\.comment).count, 0, "some records carry user comments")
        XCTAssertEqual(HistoricalTestData.records(count: 0), [])
    }

    func testRecordsWrittenBeforeCommentsAndShipCellsStillLoad() throws {
        let json = """
        {"records":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","date":0,"strategy":"CrissCross","skillLevel":5,"outcome":"win","shotCount":42}]}
        """
        let history = try JSONDecoder().decode(MatchHistory.self, from: Data(json.utf8))
        XCTAssertEqual(history.records.count, 1)
        XCTAssertNil(history.records[0].comment)
        XCTAssertNil(history.records[0].playerShipCells)
    }

    func testFinishedMatchRecordCarriesThePlayersFleetForThePersonalities() async {
        var finished: MatchRecord?
        let match = SoloMatch(seed: 3, thinkDelay: .zero, onFinished: { finished = $0 })
        match.shuffleFleets()
        let fleet = Set(match.game.myShips.flatMap(\.cells))
        match.startBattle()
        var cell = 0
        while !match.game.isGameOver, cell < 560 {
            match.playerFire(at: GridPoint(x: cell % 14, y: (cell / 14) % 10, z: cell / 140))
            await match.waitForAITurn()
            cell += 1
        }
        XCTAssertEqual(finished.map { Set($0.playerShipCells ?? []) }, fleet)
    }

    // MARK: - SOFT-019

    func testFirstSoloVictoryUnlocksFriendInvitesAndItStaysUnlocked() throws {
        let store = PlayerProgressStore(url: file("p.json"))
        XCTAssertFalse(try store.load().friendInvitesUnlocked)
        var result = try store.record(.loss)
        XCTAssertFalse(result.progress.friendInvitesUnlocked, "a loss unlocks nothing")
        XCTAssertFalse(result.justUnlocked)
        result = try store.record(.win)
        XCTAssertTrue(result.progress.friendInvitesUnlocked)
        XCTAssertTrue(result.justUnlocked, "the first win is the one that unlocks")
        result = try store.record(.loss)
        XCTAssertTrue(result.progress.friendInvitesUnlocked, "a later loss does not lock it again")
        result = try store.record(.win)
        XCTAssertFalse(result.justUnlocked, "only the first win announces an unlock")
        XCTAssertEqual(try store.load().soloWins, 2)
        XCTAssertEqual(try store.load().soloLosses, 2)
    }

    func testRecorderWritesHistoryAndProgressTogether() throws {
        let history = MatchHistoryStore(url: file("hh.json")), progress = PlayerProgressStore(url: file("pp.json"))
        let record = MatchRecord(strategy: "DumbScan", skillLevel: 0, outcome: .win, shotCount: 99)
        let problems = SoloRecorder.record(record, history: history, progress: progress, reporter: NoopReporter())
        XCTAssertEqual(problems, [])
        XCTAssertEqual(try history.load().records, [record])
        XCTAssertTrue(try progress.load().friendInvitesUnlocked)
    }
}

private struct NoopReporter: GameCenterReporting {
    func submit(_ scores: [LeaderboardScore]) async throws {}
    func report(_ updates: [AchievementUpdate]) async throws {}
}
