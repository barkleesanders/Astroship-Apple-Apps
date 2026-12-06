//  GameCenterSDK.swift
//
//  Created by Blaze Sanders on 2026-11-01
//  For support email dev@astroship.store at Sol-X LLC

// Game Center sign-in starter for iOS/iPadOS 15+.
//
// Setup:
// 1. Add this file to your app target, replacing the existing empty placeholder.
// 2. In Xcode > Signing & Capabilities, add Game Center. Configure the matching
//    bundle ID and enable Game Center for your app in App Store Connect.
// 3. In MyApp.swift, change ContentView() to:
//        ContentView().gameCenterConnection()
//
// Optional status UI inside any SwiftUI view:
//    @ObservedObject private var gameCenter = GameCenterSDK.shared
//    Text(gameCenter.playerName ?? gameCenter.statusMessage)
//
// Authentication only: matchmaking and Astroship move synchronization are not implemented. 
// Never use playerName as a unique player identifier.

import Combine
@preconcurrency import GameKit
import SwiftUI

/** GameCenterSDK signs the local player in to Game Center and publishes the status the lobby shows (INTE-011).
    Game Center is optional: whatever GameKit does (errors, rejects the app, never answers) ends in a state the lobby
    can show, never in a trap.
*/
@MainActor
final class GameCenterSDK: ObservableObject {
    static let shared = GameCenterSDK(backend: GameCenterBackends.forLaunch())

    // Sleeps for a duration. A test passes one that returns at once.
    typealias Sleeper = @Sendable (Duration) async -> Void

    @Published private(set) var isAuthenticated = false
    // Set once GameKit's authenticate handler has fired with a result (or the watchdog gave up waiting).
    // The lobby shows "Try again" only after an attempt has resolved,
    // never while the first connection is still in flight.
    @Published private(set) var authenticationAttempted = false
    @Published private(set) var playerName: String?
    @Published private(set) var playerID: String?
    @Published private(set) var statusMessage = "Game Center has not started."
    @Published private(set) var errorMessage: String?
    @Published fileprivate var signInPresentation: SignInPresentation?

    // The backend answering for GameKit, how long to wait for it, and how to wait.
    let backend: any GameCenterBackend
    private let watchdogTimeout: Duration
    private let sleeper: Sleeper
    // The task that gives up waiting for GameKit. Visible so a test can wait for it.
    private(set) var watchdogTask: Task<Void, Never>?

    private var hasStarted = false
    // The error from the most recent auth attempt, if any. Kept so
    // signInDismissed() can show the same friendly message the handler
    // showed, instead of falling back to the raw error text.
    private var lastAuthError: Error?

    // Makes a sign-in service on a backend. The app uses `shared`; a test passes its own backend and sleeper.
    init(backend: any GameCenterBackend,
         watchdogTimeout: Duration = .seconds(15),
         sleeper: @escaping Sleeper = { try? await Task.sleep(for: $0) }) {
        self.backend = backend
        self.watchdogTimeout = watchdogTimeout
        self.sleeper = sleeper
    }

    /// Install once. GameKit may call the handler repeatedly as sign-in changes.
    /// Call after attaching gameCenterConnection() to the visible root view.
    func authenticate() {
        guard !hasStarted else { return }
        hasStarted = true
        statusMessage = "Connecting to Game Center…"
        armWatchdog()

        // GameKit owns the callback queue and may answer from any thread: hop to the main actor explicitly.
        backend.startAuthentication { [weak self] update in
            Task { @MainActor [weak self] in self?.apply(update) }
        }
    }

    /// Retry authentication after a failure. authenticate() runs once by
    /// design (hasStarted guard); this resets the guard so the lobby's
    /// "Try again" button can re-run it without relaunching the app.
    /// Re-setting GKLocalPlayer's authenticateHandler is the supported
    /// way to re-trigger it; GameKit calls the handler again with the
    /// current sign-in state.
    func retryAuthentication() {
        hasStarted = false
        authenticationAttempted = false
        authenticate()
    }

    // Starts the timer that gives up waiting for GameKit.
    private func armWatchdog() {
        watchdogTask?.cancel()
        let timeout = watchdogTimeout
        let sleeper = sleeper
        watchdogTask = Task { [weak self] in
            await sleeper(timeout)
            guard !Task.isCancelled else { return }
            self?.watchdogFired()
        }
    }

    // GameKit has not answered in time (no account service, app not registered, entitlement missing). The lobby
    // moves from "Connecting…" to the not-signed-in state so Try again appears and solo play is unaffected.
    private func watchdogFired() {
        guard !authenticationAttempted else { return }
        authenticationAttempted = true
        statusMessage = "Game Center did not respond. You can still play solo; tap Try again to retry."
    }

    // Applies one answer from GameKit to the published state.
    private func apply(_ update: GameCenterAuthUpdate) {
        watchdogTask?.cancel()
        authenticationAttempted = true
        errorMessage = update.error?.localizedDescription
        lastAuthError = update.error
        setPlayer(update.player)

        if let controller = update.signInController {
            statusMessage = "Sign in to Game Center to connect."
            signInPresentation = SignInPresentation(controller: controller)
            return
        }

        signInPresentation = nil
        if isAuthenticated {
            statusMessage = "Connected to Game Center."
        } else {
            statusMessage = friendlyAuthMessage(for: update.error)
        }
    }

    // Turns a GameKit auth error into something the player can act on.
    // The raw NSError text ("local player has not been authenticated")
    // says what happened but not what to do about it.
    // - Code 2, cancelled: the sign-in prompt was dismissed, or Game
    //   Center is turned off on the device.
    // - Code 3, communications failure: Game Center could not be reached.
    // - Code 6, not authenticated: no Apple ID is signed in to Game Center.
    // Anything else (an app Game Center does not recognize, a missing entitlement) gets a plain sentence that says
    // solo play still works; the raw reason stays in `errorMessage`.
    private func friendlyAuthMessage(for error: Error?) -> String {
        guard let error else {
            return "Game Center is unavailable or you are signed out. \(BuildEnvironment.signInInstruction)"
        }
        if let gkError = error as? GKError {
            switch gkError.code {
            case .cancelled:
                return "Game Center sign-in was canceled. \(BuildEnvironment.signInInstruction)"
            case .communicationsFailure:
                return "Couldn't reach Game Center. Check your connection, then tap Try again."
            case .notAuthenticated:
                return "You're not signed in to Game Center. \(BuildEnvironment.signInInstruction)"
            default:
                break
            }
        }
        return "Game Center isn't available right now. You can still play solo; tap Try again to retry."
    }

    private func setPlayer(_ player: GameCenterPlayer?) {
        isAuthenticated = player != nil
        playerName = player?.name
        playerID = player?.id
    }

    fileprivate func signInDismissed() {
        setPlayer(backend.currentPlayer)
        statusMessage = isAuthenticated
            ? "Connected to Game Center."
            : friendlyAuthMessage(for: lastAuthError)
    }
}

/** SignInPresentation wraps the sign-in controller GameKit hands us. */
fileprivate struct SignInPresentation: Identifiable {
    let id = UUID()
    let controller: PlatformViewController
}

/** Presents the exact authentication controller supplied by GameKit.
*/
@MainActor
fileprivate struct GameCenterSignInView: View {
    let controller: PlatformViewController

    var body: some View {
        PlatformControllerHost(controller: controller)
    }
}

/** GameCenterConnectionModifier starts authentication and presents the sign-in sheet on the root view. */
@MainActor
fileprivate struct GameCenterConnectionModifier: ViewModifier {
    @ObservedObject private var gameCenter = GameCenterSDK.shared

    /// Wraps the content with the sign-in sheet and starts authentication.
    func body(content: Content) -> some View {
        content
            .sheet(
                item: $gameCenter.signInPresentation,
                onDismiss: { gameCenter.signInDismissed() }
            ) { presentation in
                GameCenterSignInView(controller: presentation.controller)
                    .interactiveDismissDisabled()
            }
            .task { gameCenter.authenticate() }
    }
}

extension View {
    /// Apply once to the root view of your game's primary window.
    @MainActor
    func gameCenterConnection() -> some View {
        modifier(GameCenterConnectionModifier())
    }
}
