//  VoiceTests.swift
//
//  INTE-009 (the VoiceCommand seam), INTE-010 / INTE-002 (Siri play through AppIntents), D-04 (rows, columns and
//  layers are spoken from 1). A fake driver stands in for Siri / a speech recogniser.

import AppIntents
import XCTest
@testable import Astroship_Apple_Apps

/// A voice driver that just replays phrases, the way a speech recogniser would.
@MainActor
private final class FakeVoiceDriver: VoiceCommandDriver {
    var receiver: (any VoiceCommandReceiver)?
    private(set) var started = false
    private(set) var replies: [VoiceCommandOutcome] = []
    func start() { started = true }
    func stop() { started = false }
    /// Hears a phrase and passes the command on, as a real driver would.
    func hear(_ phrase: String) {
        guard started, let command = VoiceCommandParser.parse(phrase), let receiver else { return }
        replies.append(receiver.handle(command))
    }
}

final class VoiceParserTests: XCTestCase {
    func testParsesDigitsAndWords() {
        XCTAssertEqual(VoiceCommandParser.parse("Fire at row 3 column 4"), .fire(row: 3, column: 4, layer: 1))
        XCTAssertEqual(VoiceCommandParser.parse("fire row three, column fourteen, layer two"), .fire(row: 3, column: 14, layer: 2))
        XCTAssertEqual(VoiceCommandParser.parse("Shoot at row 10 col 1 layer 4!"), .fire(row: 10, column: 1, layer: 4))
        XCTAssertEqual(VoiceCommandParser.parse("start battle"), .startBattle)
        XCTAssertEqual(VoiceCommandParser.parse("Shuffle the fleet"), .shuffleFleet)
        XCTAssertEqual(VoiceCommandParser.parse("what happened"), .status)
    }

    func testIgnoresWhatItDoesNotUnderstand() {
        for phrase in ["", "hello", "fire", "fire at row 3", "row 3 column 4", "fire at row banana column 2"] {
            XCTAssertNil(VoiceCommandParser.parse(phrase), phrase)
        }
    }

    func testSpokenNumbersStartAtOneAndBecomeZeroBasedCells() {
        XCTAssertEqual(VoiceCommand.fire(row: 1, column: 1, layer: 1).point, GridPoint(x: 0, y: 0, z: 0))
        XCTAssertEqual(VoiceCommand.fire(row: 3, column: 4, layer: 2).point, GridPoint(x: 3, y: 2, z: 1))
        XCTAssertNil(VoiceCommand.fire(row: 0, column: 4, layer: 1).point)
        XCTAssertNil(VoiceCommand.fire(row: 1, column: -1, layer: 1).point)
        XCTAssertNil(VoiceCommand.startBattle.point)
        // What VoiceOver reads back is the same numbering.
        XCTAssertEqual(CellState.spoken(GridPoint(x: 3, y: 2, z: 1)), "Row 3, Column 4, Layer 2")
    }
}

@MainActor
final class VoiceMatchTests: XCTestCase {

    private func driver(for match: SoloMatch) -> FakeVoiceDriver {
        let driver = FakeVoiceDriver()
        driver.receiver = match
        driver.start()
        return driver
    }

    func testAWholeTurnBySpeech() async {
        let match = SoloMatch(seed: 5, thinkDelay: .zero)
        let voice = driver(for: match)
        voice.hear("shuffle fleet")
        voice.hear("start battle")
        XCTAssertEqual(match.game.phase, .battle)
        voice.hear("fire at row 3 column 4")
        XCTAssertEqual(match.playerShots, 1)
        XCTAssertEqual(match.game.opponentGrid[0][2][3] == .fog, false, "row 3 column 4 is the cell (3, 2, 0)")
        XCTAssertTrue(voice.replies.last?.spoken.contains("row 3, column 4, layer 1") ?? false, voice.replies.last?.spoken ?? "")
        await match.waitForAITurn()
        voice.hear("what happened")
        XCTAssertTrue(voice.replies.last?.accepted ?? false)
        XCTAssertTrue(voice.replies.last?.spoken.contains("It is your turn.") ?? false)
    }

    func testRefusalsAreSpokenNotSilent() {
        let match = SoloMatch(seed: 5, thinkDelay: .zero)
        let voice = driver(for: match)
        voice.hear("fire at row 1 column 1")   // no fleet, no battle yet
        XCTAssertEqual(voice.replies.last?.accepted, false)
        XCTAssertEqual(match.playerShots, 0)
        voice.hear("start battle")
        XCTAssertEqual(voice.replies.last?.accepted, false, "cannot start before a fleet exists")
        match.shuffleFleets(); match.startBattle()
        voice.hear("shuffle fleet")
        XCTAssertEqual(voice.replies.last?.accepted, false, "cannot shuffle during the battle")
        voice.hear("fire at row 11 column 1")
        XCTAssertEqual(voice.replies.last?.accepted, false, "row 11 is off the 10 row board")
        XCTAssertEqual(match.playerShots, 0)
        XCTAssertEqual(match.handle(.fire(row: 0, column: 1, layer: 1)).spoken, "Rows, columns and layers start at 1.")
    }

    func testAStoppedDriverHearsNothing() {
        let match = SoloMatch(seed: 5, thinkDelay: .zero)
        let voice = driver(for: match)
        voice.stop()
        voice.hear("shuffle fleet")
        XCTAssertTrue(voice.replies.isEmpty)
        XCTAssertTrue(match.game.myShips.isEmpty)
    }

    // MARK: - AppIntents (INTE-010)

    func testSiriIntentsRunTheSameCommands() async throws {
        let session = SoloSession.shared
        let match = SoloMatch(seed: 9, thinkDelay: .zero)
        match.shuffleFleets()
        session.activeMatch = match
        defer { session.activeMatch = nil; session.requestedSettings = nil }

        _ = try await StartBattleIntent().perform()
        XCTAssertEqual(match.game.phase, .battle)

        var fire = FireAtCellIntent()
        fire.row = 2; fire.column = 5; fire.layer = 1
        _ = try await fire.perform()
        XCTAssertEqual(match.playerShots, 1)
        XCTAssertNotEqual(match.game.opponentGrid[0][1][4], .fog, "row 2 column 5 is (4, 1, 0)")
        await match.waitForAITurn()
        _ = try await MatchStatusIntent().perform()

        var start = StartSoloMatchIntent()
        start.skillLevel = 99
        _ = try await start.perform()
        XCTAssertEqual(session.requestedSettings, SoloSettings.forPlayer(skillLevel: 10), "out-of-range levels are clamped")
    }

    func testIntentsWithoutAMatchOnScreenExplainInsteadOfCrashing() {
        let session = SoloSession.shared
        session.activeMatch = nil
        let outcome = session.handle(.fire(row: 1, column: 1, layer: 1))
        XCTAssertFalse(outcome.accepted)
        XCTAssertTrue(outcome.spoken.contains("no solo match"))
    }

    func testTheShortcutsProviderListsEveryIntent() {
        XCTAssertEqual(AstroshipShortcuts.appShortcuts.count, 4)
    }
}
