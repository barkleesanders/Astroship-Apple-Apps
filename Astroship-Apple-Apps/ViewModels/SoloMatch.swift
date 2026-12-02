//  SoloMatch.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  One solo match against the computer (SOFT-002). It owns the GameState and drives the AI:
//  - the AI fires exactly once per turn, and only when it is the AI's turn (SOFT-015),
//  - the AI's shot is chosen OFF the main thread, so the board stays responsive while it thinks (SOFT-015),
//  - the AI's shot goes through the same GameState validation as a human's (SOFT-011),
//  - a finished match is handed to `onFinished` as a MatchRecord (SOFT-021).
//  The human is `.me`; the computer is `.opponent`.

import Combine
import Foundation

@MainActor
final class SoloMatch: ObservableObject {
    @Published private(set) var game = GameState()
    /// The newest thing that happened, in words. The view shows it on screen AND announces it to VoiceOver,
    /// so nothing is conveyed by sound alone (INTE-005, SOFT-022).
    @Published private(set) var lastEvent = "Place your fleet."
    @Published private(set) var isAIThinking = false
    /// Shots the player has fired this match.
    @Published private(set) var playerShots = 0
    /// Set once, when the match ends.
    @Published private(set) var finishedRecord: MatchRecord?

    let settings: SoloSettings

    private let ai: any GameAI
    private var random: SeededGenerator
    private let thinkDelay: Duration
    private let onFinished: (MatchRecord) -> Void
    private var aiTask: Task<Void, Never>?
    /// Bumped on every reset so an AI turn started before the reset can never touch the new match.
    private var generation = 0

    /// - Parameters:
    ///   - seed: makes the match reproducible (SOFT-010). Defaults to a fresh random seed.
    ///   - thinkDelay: a short pause before the computer fires, so the player can follow the turn. Zero in tests.
    ///   - onFinished: called once with the MatchRecord when the match ends.
    ///   - ai: overrides the opponent `settings.strategy` names. For tests that need to observe the AI.
    init(settings: SoloSettings = SoloSettings(),
         ai: (any GameAI)? = nil,
         seed: UInt64 = UInt64.random(in: .min ... .max),
         thinkDelay: Duration = .milliseconds(600),
         onFinished: @escaping (MatchRecord) -> Void = { _ in }) {
        self.settings = settings
        self.ai = ai ?? settings.strategy.makeAI()
        self.random = SeededGenerator(seed: seed)
        self.thinkDelay = thinkDelay
        self.onFinished = onFinished
    }

    // MARK: - Placement

    /// Throws away the current match and lays out two fresh random fleets (seven ships each).
    /// ASSUMED: ships are straight lines (the I footprint) because the X / T / Y footprints are not defined yet.
    func shuffleFleets() {
        cancelAITurn()
        var fresh = GameState()
        do {
            try AIFleet.placeStraightFleet(on: &fresh, forOpponent: false, using: &random)
            try AIFleet.placeStraightFleet(on: &fresh, forOpponent: true, using: &random)
            game = fresh
            playerShots = 0
            finishedRecord = nil
            lastEvent = "Fleet placed. Start the battle when you are ready."
        } catch {
            lastEvent = error.localizedDescription
        }
    }

    func startBattle() {
        do {
            try game.beginBattle()
            lastEvent = "Battle started. Your shot."
        } catch {
            lastEvent = error.localizedDescription
        }
    }

    // MARK: - Battle

    /// The player fires at the computer's grid. Invalid shots change nothing and say why in `lastEvent`.
    /// A valid shot hands the turn to the computer, which answers once.
    func playerFire(at point: GridPoint) {
        guard !isAIThinking else { return }
        do {
            let result = try game.fire(at: point, atOpponent: true)
            playerShots += 1
            lastEvent = "You fired at \(describe(point)): \(describe(result))."
            if game.isGameOver {
                finish()
            } else {
                scheduleAITurn()
            }
        } catch {
            lastEvent = error.localizedDescription
        }
    }

    /// Waits for the computer's turn in flight, if any. For tests.
    func waitForAITurn() async {
        await aiTask?.value
    }

    private func scheduleAITurn() {
        let thisGeneration = generation
        isAIThinking = true
        aiTask = Task { [weak self] in
            await self?.runAITurn(generation: thisGeneration)
        }
    }

    private func runAITurn(generation thisGeneration: Int) async {
        let snapshot = game
        let generator = random
        let ai = self.ai

        // The shot is chosen on a background task: GameState, the AIs and SeededGenerator are nonisolated value types.
        let (shot, advanced) = await Task.detached(priority: .userInitiated) { () -> (GridPoint, SeededGenerator) in
            var local = generator
            let shot = ai.nextShot(on: snapshot, firingAt: .me, using: &local)
            return (shot, local)
        }.value

        if thinkDelay > .zero {
            try? await Task.sleep(for: thinkDelay)
        }

        // The match may have been reset or finished while the AI was thinking. Only fire on the AI's own turn.
        guard thisGeneration == generation, !Task.isCancelled,
              game.phase == .battle, game.currentTurn == .opponent else {
            if thisGeneration == generation { isAIThinking = false }
            return
        }
        random = advanced
        do {
            let result = try game.fire(at: shot, atOpponent: false)
            lastEvent = "Computer fired at \(describe(shot)): \(describe(result))."
        } catch {
            lastEvent = "The computer's shot was rejected: \(error.localizedDescription)"
        }
        isAIThinking = false
        if game.isGameOver { finish() }
    }

    private func cancelAITurn() {
        generation += 1
        aiTask?.cancel()
        aiTask = nil
        isAIThinking = false
    }

    private func finish() {
        guard finishedRecord == nil, let winner = game.winner else { return }
        let record = MatchRecord(
            strategy: settings.strategy.rawValue,
            skillLevel: settings.skillLevel,
            outcome: winner == .me ? .win : .loss,
            shotCount: playerShots
        )
        finishedRecord = record
        lastEvent = winner == .me ? "You win! Every enemy ship is sunk." : "You lose. Every one of your ships is sunk."
        onFinished(record)
    }

    // MARK: - Words

    private func describe(_ point: GridPoint) -> String {
        "row \(point.y), column \(point.x), layer \(point.z)"
    }

    private func describe(_ result: ShotResult) -> String {
        switch result {
        case .miss: "miss"
        case .hit: "hit"
        case .sunk: "hit, and the ship is sunk"
        }
    }
}
