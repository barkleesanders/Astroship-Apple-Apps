//  GameCenterReporting.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Game Center leaderboards and achievements (SYSA-004). The definitions below are the single list of IDs the
//  app reports. Creating the same IDs in App Store Connect (Game Center > Leaderboards / Achievements) is an
//  external step that needs the real bundle ID: docs/GAME-CENTER-SETUP.md lists every field.
//  The planner is pure Swift and tested; GameKitReporter makes the real GameKit calls.

import Foundation
@preconcurrency import GameKit

/** One achievement the app can report.
*/
nonisolated struct AchievementDefinition: Equatable {
    let id: String
    let title: String
    let detail: String
    let points: Int
}

/** A score for a leaderboard.
*/
nonisolated struct LeaderboardScore: Equatable {
    let leaderboardID: String
    let value: Int
}

/** An achievement's progress, 0 to 100.
*/
nonisolated struct AchievementUpdate: Equatable {
    let id: String
    let percentComplete: Double
}

/** The IDs and the rules for earning them.
    - Leaderboards: fewest shots in a won match (lower is better), and total solo wins (higher is better).
    - Achievements: first victory, ten victories, a win against level 10, a win in 2D-only mode is not special.
*/
nonisolated enum GameCenterCatalog {
    static let fewestShotsLeaderboard = "astroship.leaderboard.fewest-shots"
    static let soloWinsLeaderboard = "astroship.leaderboard.solo-wins"

    static let firstVictory = AchievementDefinition(
        id: "astroship.achievement.first-victory", title: "First Victory", detail: "Win a solo match.", points: 10)
    static let tenVictories = AchievementDefinition(
        id: "astroship.achievement.ten-victories", title: "Ten Victories", detail: "Win ten solo matches.", points: 25)
    static let beatLevelTen = AchievementDefinition(
        id: "astroship.achievement.beat-level-10", title: "Top Gun", detail: "Beat a level 10 computer opponent.", points: 50)

    static let achievements = [firstVictory, tenVictories, beatLevelTen]
    static let leaderboardIDs = [fewestShotsLeaderboard, soloWinsLeaderboard]

    /// What to report after a finished solo match. `progress` already includes this match.
    /// A lost match reports nothing.
    static func plan(after record: MatchRecord,
                     progress: PlayerProgress) -> (scores: [LeaderboardScore], achievements: [AchievementUpdate]) {
        guard record.outcome == .win else { return ([], []) }
        let scores = [
            LeaderboardScore(leaderboardID: fewestShotsLeaderboard, value: record.shotCount),
            LeaderboardScore(leaderboardID: soloWinsLeaderboard, value: progress.soloWins),
        ]
        var updates = [AchievementUpdate(id: firstVictory.id, percentComplete: 100)]
        updates.append(AchievementUpdate(id: tenVictories.id, percentComplete: min(100, Double(progress.soloWins) * 10)))
        if record.skillLevel == SoloSettings.skillRange.upperBound, record.strategy == AIStrategy.crissCross.rawValue {
            updates.append(AchievementUpdate(id: beatLevelTen.id, percentComplete: 100))
        }
        return (scores, updates)
    }
}

/** Something that can send scores and achievements to Game Center: GameKit in the app, a fake in a test.
*/
nonisolated protocol GameCenterReporting: Sendable {
    /// Submits scores to their leaderboards.
    func submit(_ scores: [LeaderboardScore]) async throws
    /// Reports achievement progress.
    func report(_ updates: [AchievementUpdate]) async throws
}

/** The real GameKit calls. Needs a signed-in local player; does nothing (and says so) without one.
*/
nonisolated struct GameKitReporter: GameCenterReporting {
    enum ReportError: Error, LocalizedError {
        case notSignedIn
        var errorDescription: String? { "Sign in to Game Center to submit scores." }
    }

    /// Submits each score with GameKit.
    func submit(_ scores: [LeaderboardScore]) async throws {
        let player = GKLocalPlayer.local
        guard player.isAuthenticated else { throw ReportError.notSignedIn }
        for score in scores {
            try await GKLeaderboard.submitScore(score.value, context: 0, player: player, leaderboardIDs: [score.leaderboardID])
        }
    }

    /// Reports each achievement with GameKit.
    func report(_ updates: [AchievementUpdate]) async throws {
        guard GKLocalPlayer.local.isAuthenticated else { throw ReportError.notSignedIn }
        let achievements = updates.map { update -> GKAchievement in
            let achievement = GKAchievement(identifier: update.id)
            achievement.percentComplete = update.percentComplete
            achievement.showsCompletionBanner = true
            return achievement
        }
        try await GKAchievement.report(achievements)
    }
}

/// Reports one finished match. Returns an error message when something failed, nil when all went through.
nonisolated func reportToGameCenter(_ record: MatchRecord,
                                    progress: PlayerProgress,
                                    using reporter: any GameCenterReporting) async -> String? {
    let plan = GameCenterCatalog.plan(after: record, progress: progress)
    do {
        if !plan.scores.isEmpty { try await reporter.submit(plan.scores) }
        if !plan.achievements.isEmpty { try await reporter.report(plan.achievements) }
        return nil
    } catch {
        return error.localizedDescription
    }
}
