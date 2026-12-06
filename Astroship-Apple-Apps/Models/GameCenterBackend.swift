//  GameCenterBackend.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-05
//  For support email dev@astroship.store
//
//  The one seam between the app and GameKit's sign-in. Everything the lobby shows about Game Center comes from a
//  GameCenterBackend, so a test (or a debug launch argument) can stand in for a GameKit that is signed out, that
//  rejects the app (missing entitlement, app not registered) or that never answers, and the app has to survive all
//  three: Game Center is optional, solo play never depends on it.

import Foundation
@preconcurrency import GameKit

/** The signed-in Game Center player, copied out of GameKit so it can cross threads.
*/
nonisolated struct GameCenterPlayer: Equatable, Sendable {
    let name: String
    let id: String
}

/** One answer from GameKit's authenticate handler: a sign-in screen to show, an error, and who is signed in.
*/
nonisolated struct GameCenterAuthUpdate: Sendable {
    var signInController: PlatformViewController?
    var error: Error?
    var player: GameCenterPlayer?
}

/** Something that can sign the local player in to Game Center: GameKit in the app, a stand-in in a test.
    GameKit calls back on a queue of its own, so `deliver` may be called from any thread.
*/
nonisolated protocol GameCenterBackend: Sendable {
    // The signed-in player right now, or nil when nobody is signed in.
    var currentPlayer: GameCenterPlayer? { get }
    /// Starts authentication. `deliver` is called each time GameKit has news, possibly never.
    func startAuthentication(deliver: @escaping @Sendable (GameCenterAuthUpdate) -> Void)
}

/** The real GameKit.
*/
nonisolated struct GameKitBackend: GameCenterBackend {
    var currentPlayer: GameCenterPlayer? { Self.snapshot() }

    /// Installs GameKit's authenticate handler. The handler copies what it needs and forwards it, nothing more.
    func startAuthentication(deliver: @escaping @Sendable (GameCenterAuthUpdate) -> Void) {
        GKLocalPlayer.local.authenticateHandler = { controller, error in
            deliver(GameCenterAuthUpdate(signInController: controller, error: error, player: Self.snapshot()))
        }
    }

    // The local player as plain values, or nil when not authenticated.
    private static func snapshot() -> GameCenterPlayer? {
        let player = GKLocalPlayer.local
        guard player.isAuthenticated else { return nil }
        return GameCenterPlayer(name: player.displayName, id: player.gamePlayerID)
    }
}

/** The ways a debug build can make Game Center fail on purpose (launch argument `-AstroshipGameCenter <mode>`).
    - `notSignedIn`: GameKit answers "local player has not been authenticated".
    - `unavailable`: GameKit rejects the app, as it does for a missing entitlement or an unregistered bundle ID.
    - `silent`: GameKit never answers.
*/
nonisolated enum GameCenterFailureMode: String, CaseIterable, Sendable {
    case notSignedIn = "not-signed-in"
    case unavailable
    case silent

    static let argumentName = "-AstroshipGameCenter"

    /// The mode a launch argument list asks for, or nil when it asks for none or names an unknown one.
    static func from(arguments: [String]) -> GameCenterFailureMode? {
        guard let flag = arguments.firstIndex(of: argumentName), arguments.indices.contains(flag + 1) else { return nil }
        return GameCenterFailureMode(rawValue: arguments[flag + 1])
    }
}

#if DEBUG
/** A GameKit that fails as asked. Debug builds only: a release build cannot be told to fail.
*/
nonisolated struct FailingGameCenterBackend: GameCenterBackend {
    let mode: GameCenterFailureMode
    var currentPlayer: GameCenterPlayer? { nil }

    /// Answers on a background queue, like GameKit does, or not at all.
    func startAuthentication(deliver: @escaping @Sendable (GameCenterAuthUpdate) -> Void) {
        let code: GKError.Code
        switch mode {
        case .silent: return
        case .notSignedIn: code = .notAuthenticated
        case .unavailable: code = .gameUnrecognized
        }
        let error = NSError(domain: GKErrorDomain, code: code.rawValue,
                            userInfo: [NSLocalizedDescriptionKey: "Forced Game Center failure (\(mode.rawValue))."])
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) {
            deliver(GameCenterAuthUpdate(signInController: nil, error: error, player: nil))
        }
    }
}
#endif

/** Picks the backend the app uses.
*/
nonisolated enum GameCenterBackends {
    /// The backend for this launch: GameKit, except that a debug build honours `-AstroshipGameCenter <mode>`.
    static func forLaunch(arguments: [String] = ProcessInfo.processInfo.arguments) -> any GameCenterBackend {
        #if DEBUG
        if let mode = GameCenterFailureMode.from(arguments: arguments) {
            return FailingGameCenterBackend(mode: mode)
        }
        #endif
        return GameKitBackend()
    }
}

/** The two player IDs an online match needs.
*/
nonisolated enum OnlineIdentity {
    /// Both IDs, or nil when either is missing, empty, or the same (nobody signed in, or GameKit gave no ID).
    static func pair(local: String?, opponent: String?) -> (local: String, opponent: String)? {
        guard let local, let opponent, !local.isEmpty, !opponent.isEmpty, local != opponent else { return nil }
        return (local, opponent)
    }
}
