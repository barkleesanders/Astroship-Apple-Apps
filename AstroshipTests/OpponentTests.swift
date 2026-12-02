//  OpponentTests.swift
//
//  SOFT-009 (skill levels, D-03), SOFT-018 (AiCarey and AiBlaze learn from the match history), SOFT-004 / SOFT-016
//  (the on-device model opponent and its tested fallback), SOFT-012 (no opponent ever sees a hidden ship).

import XCTest
@testable import Astroship_Apple_Apps

final class OpponentTests: XCTestCase {

    private func playOut(_ ai: any GameAI, seed: UInt64, depth: Int = GRID_CONSTANTS.DEPTH) throws -> Int {
        var random = SeededGenerator(seed: seed)
        var game = GameState(playableDepth: depth)
        try AIFleet.placeFleet(on: &game, forOpponent: false, using: &random)
        try AIFleet.placeFleet(on: &game, forOpponent: true, using: &random)
        try game.beginBattle()
        var shots = 0
        while !game.isGameOver {
            let mine = game.currentTurn == .me
            let shot = ai.nextShot(on: game, firingAt: mine ? .opponent : .me, using: &random)
            _ = try game.fire(at: shot, atOpponent: mine)
            if !mine { shots += 1 }
            if shots > 600 { XCTFail("runaway"); break }
        }
        return shots
    }

    // MARK: - Skill levels

    func testErrorRateFallsAsSkillRises() {
        XCTAssertEqual(CrissCrossAI(skillLevel: 10).errorRate, 0)
        XCTAssertEqual(CrissCrossAI(skillLevel: 1).errorRate, 0.36, accuracy: 1e-9)
        let rates = (1 ... 10).map { CrissCrossAI(skillLevel: $0).errorRate }
        XCTAssertEqual(rates, rates.sorted(by: >), "a higher level never errs more")
        XCTAssertEqual(CrissCrossAI(skillLevel: 99).skillLevel, 10)
        XCTAssertEqual(CrissCrossAI(skillLevel: -4).skillLevel, 1)
    }

    func testLevelTenPlaysExactlyLikeTheOriginalCrissCross() throws {
        for seed in UInt64(1) ... UInt64(5) {
            XCTAssertEqual(try playOut(CrissCrossAI(skillLevel: 10), seed: seed), try playOut(CrissCrossAI(), seed: seed))
        }
    }

    func testALowerLevelNeedsMoreShotsOnAverage() throws {
        func mean(_ level: Int) throws -> Double {
            let total = try (1 ... 30).reduce(0) { $0 + (try playOut(CrissCrossAI(skillLevel: level), seed: UInt64($1))) }
            return Double(total) / 30
        }
        let low = try mean(1), high = try mean(10)
        XCTAssertGreaterThan(low, high, "level 1 (\(low)) should be weaker than level 10 (\(high))")
    }

    func testSettingsPassTheSkillLevelToTheAI() {
        XCTAssertEqual((SoloSettings(skillLevel: 3).makeAI() as? CrissCrossAI)?.skillLevel, 3)
        XCTAssertTrue(SoloSettings(skillLevel: 0).makeAI() is DumbScanAI)
        XCTAssertTrue(SoloSettings(opponent: .carey).makeAI() is AiCareyAI)
        XCTAssertTrue(SoloSettings(opponent: .blaze).makeAI() is AiBlazeAI)
        XCTAssertTrue(SoloSettings(opponent: .onDeviceModel).makeAI() is LocalFoundationModelAI)
        XCTAssertEqual(AIStrategy.allCases.map { $0.makeAI().name }, AIStrategy.allCases.map(\.displayName))
    }

    // MARK: - SOFT-018 personalities

    func testHeatmapCountsWhereHumansHidShips() {
        let hot = GridPoint(x: 5, y: 5)
        let records = (0 ..< 3).map { _ in MatchRecord(strategy: "x", skillLevel: 1, outcome: .win, shotCount: 1, playerShipCells: [hot]) }
        let map = HistoryHeatmap(records: records + [MatchRecord(strategy: "x", skillLevel: 1, outcome: .win, shotCount: 1)])
        XCTAssertEqual(map.weight(at: hot), 4)
        XCTAssertEqual(map.weight(at: GridPoint(x: 0, y: 0)), 1, "an unused cell stays possible")
        XCTAssertTrue(HistoryHeatmap(records: []).isEmpty)
    }

    func testBlazeFiresAtTheHottestCellAndCareyLeansTowardsIt() throws {
        let hot = GridPoint(x: 6, y: 4, z: 0)
        let records = (0 ..< 20).map { _ in MatchRecord(strategy: "x", skillLevel: 1, outcome: .win, shotCount: 1, playerShipCells: [hot]) }
        let heatmap = HistoryHeatmap(records: records)
        var game = GameState()
        try AIFleet.placeFleet(on: &game, forOpponent: true, using: &SeededGeneratorBox.shared)
        let blazeShots = (1 ... 60).map { seed -> GridPoint in
            var random = SeededGenerator(seed: UInt64(seed))
            return AiBlazeAI(heatmap: heatmap).nextShot(on: game, firingAt: .opponent, using: &random)
        }
        let blazeHot = blazeShots.filter { $0 == hot }.count
        XCTAssertGreaterThan(blazeHot, 40, "Blaze goes for the hottest cell except for its 1-in-6 random shots (\(blazeHot)/60)")

        let careyShots = (1 ... 200).map { seed -> GridPoint in
            var random = SeededGenerator(seed: UInt64(seed))
            return AiCareyAI(heatmap: heatmap).nextShot(on: game, firingAt: .opponent, using: &random)
        }
        let careyHot = careyShots.filter { $0 == hot }.count
        // 20 past matches make the hot cell weigh 21; the other ~280 checkerboard cells weigh 1 each: about 7%.
        XCTAssertGreaterThan(careyHot, 200 / 40, "Carey is drawn to the hot cell (\(careyHot)/200), far above uniform (0.4)")
        XCTAssertLessThan(careyHot, 100, "but Carey is weighted, not greedy")
    }

    func testPersonalitiesWithoutHistoryStillPlayLegalCompleteGames() throws {
        for ai in [AiCareyAI(heatmap: HistoryHeatmap(records: [])) as any GameAI, AiBlazeAI(heatmap: HistoryHeatmap(records: []))] {
            for seed in UInt64(1) ... UInt64(5) {
                XCTAssertGreaterThan(try playOut(ai, seed: seed), 0)
            }
        }
    }

    func testPersonalitiesAndModelNeverSeeHiddenShips() throws {
        // Same visible results, different hidden fleets: every opponent must choose the same shot (SOFT-012).
        var ra = SeededGenerator(seed: 10), rb = SeededGenerator(seed: 20)
        var a = GameState(), b = GameState()
        try AIFleet.placeFleet(on: &a, forOpponent: true, using: &ra)
        try AIFleet.placeFleet(on: &b, forOpponent: true, using: &rb)
        try a.myShips.isEmpty ? a.placeShip(ShipAsset(), at: [GridPoint(x: 0, y: 0), GridPoint(x: 1, y: 0)]) : ()
        try b.myShips.isEmpty ? b.placeShip(ShipAsset(), at: [GridPoint(x: 0, y: 0), GridPoint(x: 1, y: 0)]) : ()
        try a.beginBattle(); try b.beginBattle()
        func visible(_ g: GameState) -> [[[CellState]]] { g.opponentGrid.map { $0.map { $0.map(\.asSeenOnEnemyGrid) } } }
        XCTAssertEqual(visible(a), visible(b))
        XCTAssertNotEqual(a.opponentShips.flatMap(\.cells), b.opponentShips.flatMap(\.cells))
        let heat = HistoryHeatmap(records: HistoricalTestData.records(count: 10))
        let ais: [any GameAI] = [AiCareyAI(heatmap: heat), AiBlazeAI(heatmap: heat), CrissCrossAI(skillLevel: 4), LocalFoundationModelAI(suggester: FakeSuggester(available: false))]
        for ai in ais {
            for seed in UInt64(1) ... UInt64(15) {
                var r1 = SeededGenerator(seed: seed), r2 = SeededGenerator(seed: seed)
                XCTAssertEqual(ai.nextShot(on: a, firingAt: .opponent, using: &r1), ai.nextShot(on: b, firingAt: .opponent, using: &r2), "\(ai.name) leaked")
            }
        }
        // The model's prompt describes only public information.
        XCTAssertEqual(LocalFoundationModelAI.prompt(for: a, firingAt: .opponent), LocalFoundationModelAI.prompt(for: b, firingAt: .opponent))
    }

    // MARK: - SOFT-004 / SOFT-016 on-device model

    func testModelShotIsUsedWhenAvailableAndLegal() async {
        let game = Self.battleGame()
        var random = SeededGenerator(seed: 1)
        let ai = LocalFoundationModelAI(suggester: FakeSuggester(answer: "I would fire at 7,3,2 because"))
        let shot = await ai.chooseShot(on: game, firingAt: .opponent, using: &random)
        XCTAssertEqual(shot, GridPoint(x: 7, y: 3, z: 2))
    }

    func testEveryUnusableModelAnswerFallsBackToALegalCrissCrossShot() async {
        var game = Self.battleGame()
        _ = try? game.fire(at: GridPoint(x: 0, y: 0, z: 0))   // my shot at (0,0,0): a resolved cell on the opponent grid
        let resolved = game.opponentGrid[0][0][0]
        XCTAssertNotEqual(resolved, .fog)
        let bad = ["", "no idea", "1,2", "99,99,99", "-1,0,0", "0,0,0", "x,y,z", "14,0,0", "0,0,4"]
        for answer in bad {
            var random = SeededGenerator(seed: 5)
            let shot = await LocalFoundationModelAI(suggester: FakeSuggester(answer: answer))
                .chooseShot(on: game, firingAt: .opponent, using: &random)
            XCTAssertTrue(isUnknown(shot, on: game.opponentGrid), "'\(answer)' produced an illegal shot \(shot)")
        }
        var random = SeededGenerator(seed: 5)
        let thrown = await LocalFoundationModelAI(suggester: FakeSuggester(throwing: true)).chooseShot(on: game, firingAt: .opponent, using: &random)
        XCTAssertTrue(isUnknown(thrown, on: game.opponentGrid))
    }

    func testUnavailableModelPlaysExactlyTheCrissCrossFallback() async {
        let game = Self.battleGame()
        let fake = FakeSuggester(available: false, answer: "7,3,2")
        for seed in UInt64(1) ... UInt64(10) {
            var r1 = SeededGenerator(seed: seed), r2 = SeededGenerator(seed: seed), r3 = SeededGenerator(seed: seed)
            let ai = LocalFoundationModelAI(suggester: fake)
            let async = await ai.chooseShot(on: game, firingAt: .opponent, using: &r1)
            XCTAssertEqual(async, CrissCrossAI().nextShot(on: game, firingAt: .opponent, using: &r2))
            XCTAssertEqual(ai.nextShot(on: game, firingAt: .opponent, using: &r3), async)
        }
        XCTAssertEqual(fake.calls, 0, "an unavailable model is never asked")
    }

    func testTheSystemModelOpponentAlwaysYieldsALegalShot() async {
        // On this machine the system model may or may not be present; either way the opponent must still play.
        let game = Self.battleGame()
        var random = SeededGenerator(seed: 2)
        let shot = await LocalFoundationModelAI().chooseShot(on: game, firingAt: .opponent, using: &random)
        XCTAssertTrue(isUnknown(shot, on: game.opponentGrid))
    }

    func testParsingTheModelAnswer() {
        XCTAssertEqual(LocalFoundationModelAI.parse("3,4,1"), GridPoint(x: 3, y: 4, z: 1))
        XCTAssertEqual(LocalFoundationModelAI.parse("(12, 9, 3)"), GridPoint(x: 12, y: 9, z: 3))
        XCTAssertNil(LocalFoundationModelAI.parse("two,three"))
    }

    private static func battleGame() -> GameState {
        var random = SeededGenerator(seed: 31)
        var game = GameState()
        try? AIFleet.placeFleet(on: &game, forOpponent: false, using: &random)
        try? AIFleet.placeFleet(on: &game, forOpponent: true, using: &random)
        try? game.beginBattle()
        return game
    }
}

/// A model stand-in for tests: scripted answers, a call counter, switchable availability.
private final class FakeSuggester: ShotSuggesting, @unchecked Sendable {
    let available: Bool
    let answer: String
    let throwing: Bool
    private let lock = NSLock()
    private var count = 0
    init(available: Bool = true, answer: String = "", throwing: Bool = false) {
        self.available = available; self.answer = answer; self.throwing = throwing
    }
    var isAvailable: Bool { available }
    var calls: Int { lock.lock(); defer { lock.unlock() }; return count }
    func suggest(prompt: String) async throws -> String {
        lock.lock(); count += 1; lock.unlock()
        if throwing { throw NSError(domain: "fake", code: 1) }
        return answer
    }
}

/// A shared dice for helpers that need one fleet and do not care which.
private enum SeededGeneratorBox {
    nonisolated(unsafe) static var shared = SeededGenerator(seed: 4242)
}
