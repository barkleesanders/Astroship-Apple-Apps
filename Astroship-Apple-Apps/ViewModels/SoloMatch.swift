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
//  - the match is saved after every move through `onChange`, so a terminated app can resume it (ELEC-010),
//  - it is also the VoiceCommandReceiver for solo play (INTE-009).
//  The human is `.me`; the computer is `.opponent`.

import Combine
import Foundation

/** SoloMatch is one solo match against the computer: it owns the GameState, drives the AI, saves progress and is the VoiceCommandReceiver for solo play. */
@MainActor
final class SoloMatch: ObservableObject {
    @Published private(set) var game = GameState()
    // The newest thing that happened, in words. The view shows it on screen AND announces it to VoiceOver,
    // so nothing is conveyed by sound alone (INTE-005, SOFT-022).
    @Published private(set) var lastEvent = "Place your fleet."
    @Published private(set) var isAIThinking = false
    // Shots the player has fired this match.
    @Published private(set) var playerShots = 0
    // Set once, when the match ends.
    @Published private(set) var finishedRecord: MatchRecord?

    let settings: SoloSettings

    private let ai: any GameAI
    private var random: SeededGenerator
    private let thinkDelay: Duration
    private let onFinished: (MatchRecord) -> Void
    private let onChange: (SoloMatchSnapshot?) -> Void
    private var aiTask: Task<Void, Never>?
    // Bumped on every reset so an AI turn started before the reset can never touch the new match.
    private var generation = 0

    // - Parameters:
    //   - seed: makes the match reproducible (SOFT-010). Defaults to a fresh random seed.
    //   - thinkDelay: a short pause before the computer fires, so the player can follow the turn. Zero in tests.
    //   - onFinished: called once with the MatchRecord when the match ends.
    //   - ai: overrides the opponent `settings.strategy` names. For tests that need to observe the AI.
    //   - history: past matches AiCarey and AiBlaze learn from (SOFT-018).
    //   - restoring: a saved match to carry on with (ELEC-010); its settings and dice replace the ones above.
    //   - onChange: called with a snapshot after every change, and with nil once the match has ended.
    init(settings: SoloSettings = SoloSettings(),
         ai: (any GameAI)? = nil,
         seed: UInt64 = UInt64.random(in: .min ... .max),
         thinkDelay: Duration = .milliseconds(600),
         history: [MatchRecord] = [],
         restoring snapshot: SoloMatchSnapshot? = nil,
         onChange: @escaping (SoloMatchSnapshot?) -> Void = { _ in },
         onFinished: @escaping (MatchRecord) -> Void = { _ in }) {
        let effective = snapshot?.settings ?? settings
        self.settings = effective
        self.ai = ai ?? effective.makeAI(history: history)
        self.random = snapshot?.random ?? SeededGenerator(seed: seed)
        self.thinkDelay = thinkDelay
        self.onFinished = onFinished
        self.onChange = onChange
        if let snapshot {
            game = snapshot.game
            playerShots = snapshot.playerShots
            lastEvent = snapshot.game.phase == .placement
                ? "Place your fleet."
                : "Welcome back. Your match carries on where you left it."
        }
    }

    // The match as it stands, for saving (ELEC-010).
    var snapshot: SoloMatchSnapshot {
        SoloMatchSnapshot(settings: settings, game: game, random: random, playerShots: playerShots)
    }

    /// Carries on after a restore: when it is the computer's turn, the computer fires.
    func resume() {
        if game.phase == .battle, game.currentTurn == .opponent, !isAIThinking {
            scheduleAITurn()
        }
    }

    private func saveProgress() {
        onChange(game.isGameOver ? nil : snapshot)
    }

    // MARK: - Placement

    /// Throws away the current match and lays out two fresh random fleets (seven ships each).
    /// Ships use every footprint (I, T, X, Y) in random orientations (SOFT-013, D-01).
    func shuffleFleets() {
        cancelAITurn()
        var fresh = GameState(playableDepth: settings.playableDepth)
        do {
            try AIFleet.placeFleet(on: &fresh, forOpponent: false, using: &random)
            try AIFleet.placeFleet(on: &fresh, forOpponent: true, using: &random)
            game = fresh
            playerShots = 0
            finishedRecord = nil
            lastEvent = "Fleet placed. Start the battle when you are ready."
        } catch {
            lastEvent = error.localizedDescription
        }
        saveProgress()
    }

    /// Uses the fleet the player placed by hand (SOFT-013); the computer's fleet is random.
    /// A plan that breaks a rule is rejected by GameState and nothing changes.
    func adoptFleet(_ plans: [PlacedShipPlan]) {
        cancelAITurn()
        var fresh = GameState(playableDepth: settings.playableDepth)
        do {
            for plan in plans {
                try fresh.placeShip(plan.asset, at: plan.cells)
            }
            try AIFleet.placeFleet(on: &fresh, forOpponent: true, using: &random)
            game = fresh
            playerShots = 0
            finishedRecord = nil
            lastEvent = "Fleet placed. Start the battle when you are ready."
        } catch {
            lastEvent = error.localizedDescription
        }
        saveProgress()
    }

    /// Starts the battle once a fleet is placed; says why in `lastEvent` when it cannot.
    func startBattle() {
        do {
            try game.beginBattle()
            lastEvent = "Battle started. Your shot."
        } catch {
            lastEvent = error.localizedDescription
        }
        saveProgress()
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
        saveProgress()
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
        let position = game
        let generator = random
        let ai = self.ai

        // The shot is chosen on a background task: GameState, the AIs and SeededGenerator are nonisolated value types.
        // `chooseShot` is `nextShot` for every AI except the on-device model, which may have to wait for its answer.
        let (shot, advanced) = await Task.detached(priority: .userInitiated) { () -> (GridPoint, SeededGenerator) in
            var local = generator
            let shot = await ai.chooseShot(on: position, firingAt: .me, using: &local)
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
        saveProgress()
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
            shotCount: playerShots,
            playerShipCells: game.myShips.flatMap(\.cells)
        )
        finishedRecord = record
        lastEvent = winner == .me ? "You win! Every enemy ship is sunk." : "You lose. Every one of your ships is sunk."
        onFinished(record)
    }

    // MARK: - Words

    // "row 3, column 4, layer 1": counted from 1, the way a person says it (D-04).
    private func describe(_ point: GridPoint) -> String {
        CellState.spoken(point).lowercased()
    }

    private func describe(_ result: ShotResult) -> String {
        switch result {
        case .miss: "miss"
        case .hit: "hit"
        case .sunk: "hit, and the ship is sunk"
        }
    }
}

// MARK: - Voice (INTE-009)

extension SoloMatch: VoiceCommandReceiver {
    /// Runs one spoken command and answers in a sentence a voice assistant can read out (INTE-010).
    func handle(_ command: VoiceCommand) -> VoiceCommandOutcome {
        switch command {
        case .startBattle:
            guard game.phase == .placement, !game.myShips.isEmpty else {
                return VoiceCommandOutcome(accepted: false, spoken: "The battle cannot be started right now.")
            }
            startBattle()
            return VoiceCommandOutcome(accepted: game.phase == .battle, spoken: lastEvent)
        case .shuffleFleet:
            guard game.phase != .battle else {
                return VoiceCommandOutcome(accepted: false, spoken: "The battle has started. The fleet can no longer be shuffled.")
            }
            shuffleFleets()
            return VoiceCommandOutcome(accepted: true, spoken: lastEvent)
        case .status:
            return VoiceCommandOutcome(accepted: true, spoken: "\(lastEvent) \(turnSentence)")
        case .fire:
            guard let point = command.point else {
                return VoiceCommandOutcome(accepted: false, spoken: "Rows, columns and layers start at 1.")
            }
            guard game.phase == .battle, game.currentTurn == .me, !isAIThinking else {
                return VoiceCommandOutcome(accepted: false, spoken: "It is not your turn to fire. \(turnSentence)")
            }
            let shotsBefore = playerShots
            playerFire(at: point)
            return VoiceCommandOutcome(accepted: playerShots > shotsBefore, spoken: lastEvent)
        }
    }

    // Whose move it is, in words.
    private var turnSentence: String {
        switch game.phase {
        case .placement: "Your fleet is being placed."
        case .battle: game.currentTurn == .me ? "It is your turn." : "The computer is aiming."
        case .over: "The match is over."
        }
    }
}
