//  GameCenterResilienceTests.swift
//
//  Round 3 (2026-12-05): Game Center is optional. Whatever GameKit does at launch or during play (answers "not signed
//  in", rejects the app as it does for a missing entitlement, never answers, answers from a background queue, answers
//  twice) the app must end in a state the lobby can show, never in a trap. The tests drive the real GameCenterSDK and
//  MatchMaking through the GameCenterBackend seam. The entitlement tests read the real project file.

import GameKit
import XCTest
@testable import Astroship_Apple_Apps

/// A GameKit stand-in whose behaviour a test scripts. `deliver` is kept so a test can answer late.
private final class ScriptedBackend: GameCenterBackend, @unchecked Sendable {
    private let lock = NSLock()
    private var starts = 0
    private var stored: (@Sendable (GameCenterAuthUpdate) -> Void)?
    private var player: GameCenterPlayer?
    private let onStart: @Sendable (@escaping @Sendable (GameCenterAuthUpdate) -> Void) -> Void

    init(player: GameCenterPlayer? = nil,
         onStart: @escaping @Sendable (@escaping @Sendable (GameCenterAuthUpdate) -> Void) -> Void = { _ in }) {
        self.player = player
        self.onStart = onStart
    }

    var currentPlayer: GameCenterPlayer? { lock.withLock { player } }
    var startCount: Int { lock.withLock { starts } }

    func startAuthentication(deliver: @escaping @Sendable (GameCenterAuthUpdate) -> Void) {
        lock.withLock { starts += 1; stored = deliver }
        onStart(deliver)
    }

    /// Answers now, from whatever thread the test is on.
    func answer(_ update: GameCenterAuthUpdate) {
        let deliver = lock.withLock { stored }
        deliver?(update)
    }
}

private func gkError(_ code: GKError.Code, _ text: String? = nil) -> NSError {
    NSError(domain: GKErrorDomain, code: code.rawValue,
            userInfo: text.map { [NSLocalizedDescriptionKey: $0] } ?? [:])
}

private let ada = GameCenterPlayer(name: "Ada", id: "G:1234")

@MainActor
final class GameCenterSignInTests: XCTestCase {
    private func makeSDK(_ backend: GameCenterBackend) -> GameCenterSDK {
        GameCenterSDK(backend: backend, watchdogTimeout: .seconds(15), sleeper: { _ in })
    }

    /// Waits (up to two seconds) for a condition that a background answer will make true.
    private func eventually(_ condition: @MainActor () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0 ..< 200 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(condition(), "the condition never became true", file: file, line: line)
    }

    // The launch case from the report: GameKit never answers (it timed out waiting for accountsd for ~10 s in the
    // simulator). The lobby must not say "Connecting…" forever.
    func testSilentGameKitIsGivenUpOnAndTryAgainIsOffered() async {
        let sdk = makeSDK(ScriptedBackend())
        sdk.authenticate()
        XCTAssertEqual(sdk.statusMessage, "Connecting to Game Center…")
        await sdk.watchdogTask?.value
        XCTAssertTrue(sdk.authenticationAttempted, "the lobby shows Try again only once an attempt has resolved")
        XCTAssertFalse(sdk.isAuthenticated)
        XCTAssertTrue(sdk.statusMessage.contains("did not respond"), sdk.statusMessage)
        XCTAssertTrue(sdk.statusMessage.contains("solo"), "it must say solo play still works: \(sdk.statusMessage)")
    }

    func testAnAnswerThatArrivesAfterTheWatchdogStillWins() async {
        let backend = ScriptedBackend()
        let sdk = makeSDK(backend)
        sdk.authenticate()
        await sdk.watchdogTask?.value
        backend.answer(GameCenterAuthUpdate(signInController: nil, error: nil, player: ada))
        await eventually { sdk.isAuthenticated }
        XCTAssertEqual(sdk.playerName, "Ada")
        XCTAssertEqual(sdk.statusMessage, "Connected to Game Center.")
    }

    func testTryAgainAsksTheBackendAgainAndRearmsTheWatchdog() async {
        let backend = ScriptedBackend()
        let sdk = makeSDK(backend)
        sdk.authenticate()
        await sdk.watchdogTask?.value
        sdk.retryAuthentication()
        XCTAssertEqual(backend.startCount, 2)
        XCTAssertFalse(sdk.authenticationAttempted, "a retry is in flight again")
        await sdk.watchdogTask?.value
        XCTAssertTrue(sdk.authenticationAttempted, "and gives up again instead of hanging")
    }

    func testAppRejectedByGameCenterIsExplainedNotEchoed() async {
        let rejected = gkError(.gameUnrecognized, "The requested operation could not be completed because this game is not recognized by Game Center.")
        let backend = ScriptedBackend { deliver in deliver(GameCenterAuthUpdate(signInController: nil, error: rejected, player: nil)) }
        let sdk = makeSDK(backend)
        sdk.authenticate()
        await eventually { sdk.authenticationAttempted }
        XCTAssertFalse(sdk.isAuthenticated)
        XCTAssertTrue(sdk.statusMessage.contains("solo"), "a rejected app still plays solo: \(sdk.statusMessage)")
        XCTAssertNotNil(sdk.errorMessage, "the raw reason is kept for the debug log")
    }

    func testNotSignedInKeepsTheSignInInstruction() async {
        let backend = ScriptedBackend { deliver in
            deliver(GameCenterAuthUpdate(signInController: nil, error: gkError(.notAuthenticated), player: nil))
        }
        let sdk = makeSDK(backend)
        sdk.authenticate()
        await eventually { sdk.authenticationAttempted }
        XCTAssertTrue(sdk.statusMessage.contains("not signed in"), sdk.statusMessage)
        XCTAssertTrue(sdk.statusMessage.contains(BuildEnvironment.signInInstruction))
    }

    // GameKit answers on a queue of its own. The answer must reach the published state without a trap.
    func testAnswerFromABackgroundThreadIsAppliedOnTheMainActor() async {
        let thread = LockedBox<Bool?>(nil)
        let backend = ScriptedBackend { deliver in
            DispatchQueue.global().async {
                thread.set(Thread.isMainThread)
                deliver(GameCenterAuthUpdate(signInController: nil, error: nil, player: ada))
            }
        }
        let sdk = makeSDK(backend)
        sdk.authenticate()
        await eventually { sdk.isAuthenticated }
        XCTAssertEqual(thread.get(), false, "positive control: the answer really came from off the main thread")
        XCTAssertEqual(sdk.playerID, "G:1234")
    }

    func testSignInScreenFromGameKitIsHandledNotTrapped() async {
        let backend = ScriptedBackend { deliver in
            deliver(GameCenterAuthUpdate(signInController: PlatformViewController(), error: nil, player: nil))
        }
        let sdk = makeSDK(backend)
        sdk.authenticate()
        await eventually { sdk.authenticationAttempted }
        XCTAssertEqual(sdk.statusMessage, "Sign in to Game Center to connect.")
        XCTAssertFalse(sdk.isAuthenticated)
    }

    func testSigningOutAfterSigningInEndsSignedOut() async {
        let backend = ScriptedBackend()
        let sdk = makeSDK(backend)
        sdk.authenticate()
        backend.answer(GameCenterAuthUpdate(signInController: nil, error: nil, player: ada))
        await eventually { sdk.isAuthenticated }
        backend.answer(GameCenterAuthUpdate(signInController: nil, error: gkError(.notAuthenticated), player: nil))
        await eventually { !sdk.isAuthenticated }
        XCTAssertNil(sdk.playerName)
        XCTAssertNil(sdk.playerID)
        XCTAssertTrue(sdk.authenticationAttempted)
    }

    // Each debug failure mode, end to end through the real SDK, as the launch smoke runs them.
    func testEveryForcedFailureModeEndsInAStateTheLobbyCanShow() async {
        for mode in GameCenterFailureMode.allCases {
            let sdk = makeSDK(FailingGameCenterBackend(mode: mode))
            sdk.authenticate()
            await sdk.watchdogTask?.value
            await eventually { sdk.authenticationAttempted }
            XCTAssertFalse(sdk.isAuthenticated, mode.rawValue)
            XCTAssertFalse(sdk.statusMessage.isEmpty, mode.rawValue)
            XCTAssertNotEqual(sdk.statusMessage, "Connecting to Game Center…", mode.rawValue)
        }
    }
}

/// A value shared with a background queue.
private final class LockedBox<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func set(_ new: Value) { lock.withLock { value = new } }
    func get() -> Value { lock.withLock { value } }
}

@MainActor
final class GameCenterMatchmakingGuardTests: XCTestCase {
    func testFindingAnOpponentWhileSignedOutReportsInsteadOfTrapping() {
        let matchmaking = MatchMaking(backend: ScriptedBackend())
        matchmaking.findOpponent()
        XCTAssertTrue(matchmaking.statusMessage.hasPrefix("Sign in to Game Center"), matchmaking.statusMessage)
        XCTAssertNotNil(matchmaking.errorMessage)
        XCTAssertFalse(matchmaking.isReady)
        XCTAssertNil(matchmaking.match)
    }

    func testSendingWithoutAMatchThrowsInsteadOfTrapping() {
        let matchmaking = MatchMaking(backend: ScriptedBackend(player: ada))
        XCTAssertThrowsError(try matchmaking.send(Data([1])))
    }

    func testLeavingWithoutAMatchIsHarmless() {
        let matchmaking = MatchMaking(backend: ScriptedBackend())
        matchmaking.leaveMatch()
        XCTAssertFalse(matchmaking.isReady)
    }
}

final class OnlineIdentityTests: XCTestCase {
    func testBothIDsAreRequired() {
        XCTAssertNil(OnlineIdentity.pair(local: nil, opponent: "G:2"))
        XCTAssertNil(OnlineIdentity.pair(local: "", opponent: "G:2"))
        XCTAssertNil(OnlineIdentity.pair(local: "G:1", opponent: nil))
        XCTAssertNil(OnlineIdentity.pair(local: "G:1", opponent: ""))
        XCTAssertNil(OnlineIdentity.pair(local: "G:1", opponent: "G:1"), "a player cannot play themself")
    }

    func testBothIDsPass() throws {
        let pair = try XCTUnwrap(OnlineIdentity.pair(local: "G:1", opponent: "G:2"))
        XCTAssertEqual(pair.local, "G:1")
        XCTAssertEqual(pair.opponent, "G:2")
    }
}

final class GameCenterFailureModeTests: XCTestCase {
    func testLaunchArgumentParsing() {
        XCTAssertEqual(GameCenterFailureMode.from(arguments: ["app", "-AstroshipGameCenter", "silent"]), .silent)
        XCTAssertEqual(GameCenterFailureMode.from(arguments: ["-AstroshipGameCenter", "not-signed-in"]), .notSignedIn)
        XCTAssertEqual(GameCenterFailureMode.from(arguments: ["-AstroshipGameCenter", "unavailable"]), .unavailable)
        XCTAssertNil(GameCenterFailureMode.from(arguments: ["app"]))
        XCTAssertNil(GameCenterFailureMode.from(arguments: ["app", "-AstroshipGameCenter"]), "no value")
        XCTAssertNil(GameCenterFailureMode.from(arguments: ["app", "-AstroshipGameCenter", "bogus"]), "unknown value")
    }

    func testDebugBuildsHonourTheArgumentAndOtherwiseUseGameKit() {
        XCTAssertTrue(GameCenterBackends.forLaunch(arguments: ["app"]) is GameKitBackend)
        #if DEBUG
        XCTAssertTrue(GameCenterBackends.forLaunch(arguments: ["-AstroshipGameCenter", "silent"]) is FailingGameCenterBackend)
        #endif
    }

    func testReleaseSourceCannotBeToldToFail() throws {
        // The failing backend and the argument check must sit inside #if DEBUG so a shipped build ignores the flag.
        let source = try String(contentsOf: ProjectFiles.appSource("Models/GameCenterBackend.swift"), encoding: .utf8)
        let failing = try XCTUnwrap(source.range(of: "struct FailingGameCenterBackend"))
        let before = source[..<failing.lowerBound]
        XCTAssertTrue(before.contains("#if DEBUG"), "FailingGameCenterBackend must be inside #if DEBUG")
        let launch = try XCTUnwrap(source.range(of: "if let mode = GameCenterFailureMode.from"))
        let beforeLaunch = source[..<launch.lowerBound]
        XCTAssertTrue(beforeLaunch.hasSuffix("#if DEBUG\n        "), "the launch-argument check must be inside #if DEBUG")
    }
}

final class GameCenterReportingResilienceTests: XCTestCase {
    private struct ThrowingReporter: GameCenterReporting {
        let error: Error
        func submit(_ scores: [LeaderboardScore]) async throws { throw error }
        func report(_ updates: [AchievementUpdate]) async throws { throw error }
    }

    private let win = MatchRecord(strategy: "CrissCross", skillLevel: 10, outcome: .win, shotCount: 77)

    func testAnyGameKitErrorBecomesAMessageNotACrash() async {
        for error in [gkError(.gameUnrecognized), gkError(.notAuthenticated), gkError(.communicationsFailure),
                      NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)] {
            var progress = PlayerProgress()
            progress.recordSoloResult(.win)
            let message = await reportToGameCenter(win, progress: progress, using: ThrowingReporter(error: error))
            XCTAssertNotNil(message)
        }
    }

    func testReportingAchievementsWhileSignedOutThrowsNotSignedIn() async {
        do {
            try await GameKitReporter().report([AchievementUpdate(id: "x", percentComplete: 100)])
            XCTFail("a signed-out report must throw")
        } catch {
            XCTAssertEqual(error as? GameKitReporter.ReportError, .notSignedIn)
        }
    }
}

/// Where the project's own files are, found from this test file's path.
enum ProjectFiles {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func appSource(_ relative: String) -> URL { root.appendingPathComponent("Astroship-Apple-Apps/\(relative)") }
    static var projectFile: URL { root.appendingPathComponent("Astroship-Apple-Apps.xcodeproj/project.pbxproj") }
}

final class GameCenterEntitlementWiringTests: XCTestCase {
    private static let entitlementsPath = "Astroship-Apple-Apps/Astroship-Apple-Apps.entitlements"

    // The build settings of one configuration block, found by the comment Xcode writes above it.
    private func settings(for title: String) throws -> String {
        let project = try String(contentsOf: ProjectFiles.projectFile, encoding: .utf8)
        let marker = try XCTUnwrap(project.range(of: "/* \(title) */ = {"), "no configuration \(title)")
        let rest = project[marker.upperBound...]
        let end = try XCTUnwrap(rest.range(of: "\n\t\t};"))
        return String(rest[..<end.lowerBound])
    }

    func testTheAppTargetSignsWithTheGameCenterEntitlementInBothConfigurations() throws {
        for configuration in ["Debug", "Release"] {
            let block = try settings(for: "\(configuration) configuration for PBXNativeTarget \"Astroship-Apple-Apps\"")
            XCTAssertTrue(block.contains("CODE_SIGN_ENTITLEMENTS = \"\(Self.entitlementsPath)\";"),
                          "\(configuration): CODE_SIGN_ENTITLEMENTS is not set to the Game Center entitlements file")
        }
    }

    func testTheEntitlementsFileGrantsGameCenter() throws {
        let data = try Data(contentsOf: ProjectFiles.appSource("Astroship-Apple-Apps.entitlements"))
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(plist["com.apple.developer.game-center"] as? Bool, true)
    }

    // The unit-test bundle is not an app and must not claim an app's entitlements.
    func testTheTestTargetDoesNotCarryTheEntitlement() throws {
        for configuration in ["Debug", "Release"] {
            let block = try settings(for: "\(configuration) configuration for PBXNativeTarget \"AstroshipTests\"")
            XCTAssertFalse(block.contains("CODE_SIGN_ENTITLEMENTS"), configuration)
        }
    }

    // No file other than the backend may install GameKit's authenticate handler or read the local player's ID.
    func testOnlyTheBackendTouchesGameKitSignIn() throws {
        let sources = ProjectFiles.root.appendingPathComponent("Astroship-Apple-Apps")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var offenders: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" && url.lastPathComponent != "GameCenterBackend.swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            for needle in ["authenticateHandler =", "GKLocalPlayer.local.gamePlayerID", "GKLocalPlayer.local.displayName"]
            where text.contains(needle) { offenders.append("\(url.lastPathComponent): \(needle)") }
        }
        XCTAssertEqual(offenders, [])
    }

    // Nothing that GameKit can reach may trap the process on purpose.
    func testGameKitFilesContainNoDeliberateTraps() throws {
        let traps = ["fatalError(", "try!", " as! ", "preconditionFailure(", "precondition(", "assertionFailure("]
        var offenders: [String] = []
        let sources = ProjectFiles.root.appendingPathComponent("Astroship-Apple-Apps")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        for case let url as URL in files where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            guard text.contains("import GameKit") else { continue }
            for trap in traps where text.contains(trap) { offenders.append("\(url.lastPathComponent): \(trap)") }
        }
        XCTAssertEqual(offenders, [])
    }
}
