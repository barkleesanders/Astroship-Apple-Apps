//  ContentView.swift
//
//  Created by Blaze Sanders on 2026-11-06
//  For support email dev@astroship.store at Sol-X LLC
//
//  The lobby. This is the first screen the app shows.
//  - Game Center status comes from GameCenterSDK (INTE-011).
//  - Play Solo opens the solo setup; an unfinished solo match is reopened on launch (ELEC-010).
//  - Finding an opponent and the match itself come from MatchMaking; Start online match plays it (SOFT-003).
//  - Friend invites unlock after the first solo victory (SOFT-019, D-05).
//  - tvOS shows the same lobby with focus-driven controls (MECH-001).

import SwiftUI

/** ContentView is the lobby, the first screen the app shows. */
struct ContentView: View {
    @ObservedObject private var gameCenter = GameCenterSDK.shared
    @ObservedObject private var matchmaking = MatchMaking.shared
    @ObservedObject private var session = GameSession.shared
    @ObservedObject private var solo = SoloSession.shared

    @State private var path: [Route] = []
    @State private var hasRestored = false
    @State private var progress = PlayerProgress()
    @State private var savedMatch: SoloMatchSnapshot?

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    Text("Astroship")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.white)
                        .accessibilityAddTraits(.isHeader)

                    Text(gameCenter.playerName.map { "Signed in as \($0)" } ?? gameCenter.statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    if !gameCenter.isAuthenticated && gameCenter.authenticationAttempted {
                        Button("Try again") { gameCenter.retryAuthentication() }
                            .buttonStyle(.bordered)
                            .a11y(.tryAgain)
                    }

                    if savedMatch != nil {
                        Button("Resume Match") { path.append(.resume) }
                            .buttonStyle(.borderedProminent)
                            .a11y(.resumeMatch)
                    }

                    NavigationLink("Play Solo", value: Route.setup)
                        .buttonStyle(.borderedProminent)
                        .a11y(.playSolo)

                    friendInvite

                    MatchMakingView()
                        .foregroundStyle(.white)

                    if matchmaking.isReady {
                        Button("Start online match") {
                            session.startOnlineMatch()
                            path.append(.online)
                        }
                        .buttonStyle(.borderedProminent)
                        .a11y(.startOnline)
                    }

                    #if DEBUG
                    debugLinkPanel
                    #endif
                }
                .padding()
            }
            .starryScreen()
            .navigationTitle("Astroship")
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .setup:
                    SoloSetupView()
                case let .solo(settings):
                    SoloBattleView(settings: settings, history: loadHistory())
                case .resume:
                    if let snapshot = SoloMatchStore.standard.load() {
                        SoloBattleView(settings: snapshot.settings, restoring: snapshot, history: loadHistory())
                    } else {
                        Text("There is no saved match.").starryScreen()
                    }
                case .history:
                    MatchHistoryView()
                case .online:
                    OnlineBattleView()
                }
            }
        }
        .onAppear(perform: refresh)
        .onChange(of: path) { _, _ in refresh() }
        .onChange(of: solo.requestedSettings) { _, settings in openRequested(settings) }
    }

    // The friend-invite button: locked until the first solo victory (SOFT-019).
    private var friendInvite: some View {
        Button(progress.friendInvitesUnlocked ? "Invite a Friend" : "Invite a Friend (win a solo match to unlock)") {
            matchmaking.findOpponent()
        }
        .buttonStyle(.bordered)
        .disabled(!progress.friendInvitesUnlocked || !gameCenter.isAuthenticated)
        .a11y(.inviteFriend)
    }

    // Reads what the lobby needs from disk: unlock state and any unfinished match. On the first appearance an
    // unfinished match is reopened (restore-on-launch, ELEC-010), and a pending Siri request is opened.
    private func refresh() {
        progress = (try? PlayerProgressStore.standard.load()) ?? PlayerProgress()
        savedMatch = SoloMatchStore.standard.load()
        if !hasRestored {
            hasRestored = true
            if let requested = solo.requestedSettings {
                openRequested(requested)
            } else if savedMatch != nil {
                path.append(.resume)
            }
        }
    }

    // Opens a match somebody asked for (a Siri shortcut), replacing whatever is on screen.
    private func openRequested(_ settings: SoloSettings?) {
        guard let settings else { return }
        solo.requestedSettings = nil
        SoloMatchStore.standard.clear()
        path = [.solo(settings)]
    }

    private func loadHistory() -> [MatchRecord] {
        (try? MatchHistoryStore.standard.load().records) ?? []
    }

    #if DEBUG
    // Debug builds only: the Game Center link test that predates the real online match.
    private var debugLinkPanel: some View {
        Group {
            if matchmaking.isReady {
                Divider()
                Text("Debug: test the link").font(.headline).foregroundStyle(.white)
                HStack {
                    Button("Send test shot (7, 5, 0)") { session.sendShot(x: 7, y: 5, z: 0) }
                        .buttonStyle(.borderedProminent)
                        .accessibilityLabel("Send test shot")
                        .accessibilityHint("Sends one encoded shot over Game Center for debugging.")
                    Button("Ping") { session.sendPing() }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Ping")
                        .accessibilityHint("Sends a connectivity check to the opponent.")
                }
                if let error = session.lastError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            }
        }
    }
    #endif
}

#Preview {
    ContentView()
}
