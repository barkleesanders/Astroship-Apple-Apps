//  ServicesTests.swift
//
//  ELEC-001/002 (EnergyLog), ELEC-006 (ThermalMonitor), ELEC-009 / SYSA-005 (backend client, OFF by default),
//  SYSA-004 (Game Center leaderboards and achievements), INTE-011 (sandbox tester note only in debug builds).
//  The energy and thermal tests check the CODE. They say nothing about watts or heat on a real device.

import XCTest
@testable import Astroship_Apple_Apps

// MARK: - ELEC-006

final class ThermalPolicyTests: XCTestCase {
    func testEveryThermalStateMapsToAnEffectsLevel() {
        XCTAssertEqual(ThermalPolicy.level(for: .nominal), .full)
        XCTAssertEqual(ThermalPolicy.level(for: .fair), .full)
        XCTAssertEqual(ThermalPolicy.level(for: .serious), .reduced)
        XCTAssertEqual(ThermalPolicy.level(for: .critical), .minimal)
        XCTAssertEqual(ThermalPolicy.level(for: .nominal, lowPowerMode: true), .reduced, "Low Power Mode asks for less")
        XCTAssertEqual(ThermalPolicy.level(for: .critical, lowPowerMode: true), .minimal, "and never for more")
    }

    func testWhatEachLevelTurnsOff() {
        XCTAssertTrue(EffectsLevel.full.animationsEnabled && EffectsLevel.full.showsBackgroundImage)
        XCTAssertFalse(EffectsLevel.reduced.animationsEnabled)
        XCTAssertTrue(EffectsLevel.reduced.showsBackgroundImage)
        XCTAssertFalse(EffectsLevel.minimal.animationsEnabled || EffectsLevel.minimal.showsBackgroundImage)
        XCTAssertTrue(EffectsLevel.full < .reduced && .reduced < .minimal)
    }

    func testNamesAreWords() {
        XCTAssertEqual([ProcessInfo.ThermalState.nominal, .fair, .serious, .critical].map(ThermalPolicy.name(of:)),
                       ["nominal", "fair", "serious", "critical"])
    }
}

@MainActor
final class ThermalMonitorTests: XCTestCase {
    func testMonitorFollowsTheInjectedStateAndNotifications() async {
        var state = ProcessInfo.ThermalState.nominal
        var lowPower = false
        let center = NotificationCenter()
        let monitor = ThermalMonitor(thermalState: { state }, lowPowerMode: { lowPower }, center: center)
        XCTAssertEqual(monitor.level, .full)

        state = .serious
        center.post(name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        await Task.yield()
        XCTAssertEqual(monitor.level, .reduced, "a thermal notification re-reads the state")

        state = .critical
        monitor.refresh()
        XCTAssertEqual(monitor.level, .minimal)

        state = .nominal; lowPower = true
        monitor.refresh()
        XCTAssertEqual(monitor.level, .reduced)
    }

    func testMonitorStartsAtTheCurrentState() {
        let monitor = ThermalMonitor(thermalState: { .critical }, lowPowerMode: { false }, center: NotificationCenter())
        XCTAssertEqual(monitor.level, .minimal)
    }
}

// MARK: - ELEC-001 / ELEC-002

private struct ScriptedProbe: EnergyProbe {
    func sample(at date: Date) -> EnergySample {
        EnergySample(date: date, thermalState: "fair", lowPowerMode: false,
                     cpuSeconds: date.timeIntervalSince1970.truncatingRemainder(dividingBy: 1000), memoryBytes: 123_456)
    }
}

@MainActor
final class EnergyLogTests: XCTestCase {
    func testRecordsAndExportsCSVWithAHeader() throws {
        let log = EnergyLog(probe: ScriptedProbe())
        log.record(at: Date(timeIntervalSince1970: 1_800_000_000))
        log.record(at: Date(timeIntervalSince1970: 1_800_000_001))
        let lines = log.csv().split(separator: "\n").map(String.init)
        XCTAssertEqual(lines.first, "time,thermal_state,low_power_mode,cpu_seconds,memory_bytes")
        XCTAssertEqual(lines.count, 3)
        XCTAssertTrue(lines[1].contains(",fair,false,"))
        let url = try log.export(to: FileManager.default.temporaryDirectory)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), log.csv())
    }

    func testLogIsBoundedSoAnHourLongMatchCannotGrowItWithoutLimit() {
        let log = EnergyLog(probe: ScriptedProbe())
        for second in 0 ..< (EnergyLog.maxSamples + 50) {
            log.record(at: Date(timeIntervalSince1970: Double(second)))
        }
        XCTAssertEqual(log.samples.count, EnergyLog.maxSamples)
        XCTAssertEqual(log.samples.first?.date, Date(timeIntervalSince1970: 50), "the oldest samples were the ones dropped")
        log.clear()
        XCTAssertTrue(log.samples.isEmpty)
    }

    func testStartSamplesOnATimerAndStopEndsIt() async throws {
        let log = EnergyLog(probe: ScriptedProbe(), interval: .milliseconds(20))
        log.start()
        XCTAssertTrue(log.isRunning)
        try await Task.sleep(for: .milliseconds(200))
        log.stop()
        let count = log.samples.count
        XCTAssertGreaterThanOrEqual(count, 3)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(log.samples.count, count, "stopped means stopped")
        XCTAssertFalse(log.isRunning)
    }

    func testTheSystemProbeReadsThisProcess() {
        let first = SystemEnergyProbe().sample(at: Date())
        var burn = 0.0
        for index in 0 ..< 3_000_000 { burn += Double(index).squareRoot() }
        XCTAssertGreaterThan(burn, 0)
        let second = SystemEnergyProbe().sample(at: Date())
        XCTAssertGreaterThan(first.memoryBytes, 0)
        XCTAssertGreaterThanOrEqual(second.cpuSeconds, first.cpuSeconds)
        XCTAssertTrue(["nominal", "fair", "serious", "critical"].contains(first.thermalState))
    }
}

// MARK: - ELEC-009 / SYSA-005

private struct StubTransport: BackendTransport {
    var status = 200
    var body = #"{"status":"ok","version":"0.1.0"}"#
    func data(from url: URL) async throws -> (Data, Int) { (Data(body.utf8), status) }
}

final class BackendTests: XCTestCase {
    func testTheBackendIsOffByDefault() async {
        XCTAssertFalse(FeatureFlags.backendEnabled)
        XCTAssertFalse(BackendConfiguration().enabled)
        let client = BackendClientFactory.make(BackendConfiguration(baseURL: URL(string: "https://example.invalid")), transport: StubTransport())
        XCTAssertTrue(client is DisabledBackendClient, "a URL alone does not turn the backend on")
        do {
            _ = try await client.health()
            XCTFail("a disabled backend answered")
        } catch {
            XCTAssertEqual(error as? BackendError, .disabled)
        }
    }

    func testEnabledNeedsAURLAndThenTalksHTTP() async throws {
        XCTAssertTrue(BackendClientFactory.make(BackendConfiguration(enabled: true, baseURL: nil), transport: StubTransport()) is DisabledBackendClient)
        let url = URL(string: "https://astroship.example")!
        let client = BackendClientFactory.make(BackendConfiguration(enabled: true, baseURL: url), transport: StubTransport())
        let health = try await client.health()
        XCTAssertEqual(health, BackendHealth(status: "ok", version: "0.1.0"))
        let failing = BackendClientFactory.make(BackendConfiguration(enabled: true, baseURL: url), transport: StubTransport(status: 503))
        do {
            _ = try await failing.health()
            XCTFail("503 accepted")
        } catch {
            XCTAssertEqual(error as? BackendError, .badStatus(503))
        }
    }
}

// MARK: - SYSA-004

private final class RecordingReporter: GameCenterReporting, @unchecked Sendable {
    var scores: [LeaderboardScore] = []
    var updates: [AchievementUpdate] = []
    var failWith: Error?
    func submit(_ scores: [LeaderboardScore]) async throws { if let failWith { throw failWith }; self.scores += scores }
    func report(_ updates: [AchievementUpdate]) async throws { if let failWith { throw failWith }; self.updates += updates }
}

final class GameCenterReportingTests: XCTestCase {
    func testCatalogIDsAreUniqueAndNamespaced() {
        let ids = GameCenterCatalog.achievements.map(\.id) + GameCenterCatalog.leaderboardIDs
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertTrue(ids.allSatisfy { $0.hasPrefix("astroship.") })
        XCTAssertTrue(GameCenterCatalog.achievements.allSatisfy { !$0.title.isEmpty && !$0.detail.isEmpty && $0.points > 0 })
        XCTAssertLessThanOrEqual(GameCenterCatalog.achievements.reduce(0) { $0 + $1.points }, 1000, "Game Center allows 1000 points in total")
    }

    func testAWinReportsScoresAndAchievementsALossReportsNothing() {
        var progress = PlayerProgress()
        progress.recordSoloResult(.win)
        let win = MatchRecord(strategy: "CrissCross", skillLevel: 10, outcome: .win, shotCount: 77)
        let plan = GameCenterCatalog.plan(after: win, progress: progress)
        XCTAssertEqual(plan.scores, [LeaderboardScore(leaderboardID: GameCenterCatalog.fewestShotsLeaderboard, value: 77),
                                     LeaderboardScore(leaderboardID: GameCenterCatalog.soloWinsLeaderboard, value: 1)])
        XCTAssertEqual(plan.achievements.map(\.id), [GameCenterCatalog.firstVictory.id, GameCenterCatalog.tenVictories.id, GameCenterCatalog.beatLevelTen.id])
        XCTAssertEqual(plan.achievements[1].percentComplete, 10)

        let loss = GameCenterCatalog.plan(after: MatchRecord(strategy: "CrissCross", skillLevel: 10, outcome: .loss, shotCount: 90), progress: progress)
        XCTAssertTrue(loss.scores.isEmpty && loss.achievements.isEmpty)

        let easy = GameCenterCatalog.plan(after: MatchRecord(strategy: "CrissCross", skillLevel: 4, outcome: .win, shotCount: 90), progress: progress)
        XCTAssertFalse(easy.achievements.contains { $0.id == GameCenterCatalog.beatLevelTen.id })
    }

    func testTenWinsCompleteTheTenVictoriesAchievement() {
        var progress = PlayerProgress()
        for _ in 0 ..< 12 { progress.recordSoloResult(.win) }
        let plan = GameCenterCatalog.plan(after: MatchRecord(strategy: "DumbScan", skillLevel: 0, outcome: .win, shotCount: 50), progress: progress)
        XCTAssertEqual(plan.achievements.first { $0.id == GameCenterCatalog.tenVictories.id }?.percentComplete, 100)
    }

    func testReportingSendsThePlanAndSurfacesFailures() async {
        var progress = PlayerProgress()
        progress.recordSoloResult(.win)
        let record = MatchRecord(strategy: "CrissCross", skillLevel: 5, outcome: .win, shotCount: 61)
        let reporter = RecordingReporter()
        let ok = await reportToGameCenter(record, progress: progress, using: reporter)
        XCTAssertNil(ok)
        XCTAssertEqual(reporter.scores.count, 2)
        XCTAssertEqual(reporter.updates.count, 2)

        let broken = RecordingReporter()
        broken.failWith = GameKitReporter.ReportError.notSignedIn
        let message = await reportToGameCenter(record, progress: progress, using: broken)
        XCTAssertEqual(message, "Sign in to Game Center to submit scores.")
    }

    func testTheRealReporterRefusesWithoutASignedInPlayer() async {
        // In the test host nobody is signed in to Game Center.
        do {
            try await GameKitReporter().submit([LeaderboardScore(leaderboardID: "x", value: 1)])
            XCTFail("submitted without a player")
        } catch {
            XCTAssertEqual(error as? GameKitReporter.ReportError, .notSignedIn)
        }
    }
}

// MARK: - INTE-011

final class BuildEnvironmentTests: XCTestCase {
    func testOnlyDebugBuildsMentionASandboxTester() {
        XCTAssertTrue(BuildEnvironment.signInInstruction(debug: true).contains("sandbox tester"))
        XCTAssertTrue(BuildEnvironment.signInInstruction(debug: true).contains("Never use a real Apple ID"))
        XCTAssertFalse(BuildEnvironment.signInInstruction(debug: false).localizedCaseInsensitiveContains("sandbox"))
    }

    func testTheTestsRunAgainstADebugBuildAndTheInstructionFollowsIt() {
        #if DEBUG
        XCTAssertTrue(BuildEnvironment.isDebugBuild)
        #else
        XCTAssertFalse(BuildEnvironment.isDebugBuild)
        #endif
        XCTAssertEqual(BuildEnvironment.signInInstruction, BuildEnvironment.signInInstruction(debug: BuildEnvironment.isDebugBuild))
    }
}
