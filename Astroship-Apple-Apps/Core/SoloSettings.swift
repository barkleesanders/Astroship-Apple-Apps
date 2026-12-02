//  SoloSettings.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Pure Swift. The solo-match setup the player chooses before a match: the computer
//  opponent's strategy and its skill level (SOFT-009).

import Foundation

/// The computer opponents a solo match can use. Both are free (SOFT-025).
nonisolated enum AIStrategy: String, Codable, CaseIterable, Equatable {
    case dumbScan = "DumbScan"
    case crissCross = "CrissCross"

    /// The name shown on the solo setup screen and stored in a MatchRecord.
    var displayName: String { rawValue }

    /// Builds the opponent this strategy names.
    func makeAI() -> any GameAI {
        switch self {
        case .dumbScan: DumbScanAI()
        case .crissCross: CrissCrossAI()
        }
    }
}

/// The player's solo choices.
/// - skillLevel runs 0 to 10, default 5. 0 is reserved for debugging; the player is only offered 1 to 10 (SOFT-009).
/// - ASSUMED (the PRD does not say what a level changes): level 0 plays DumbScan (SOFT-008 "for debugging"),
///   every level 1 to 10 plays CrissCross (SOFT-007 "the default solo opponent"). Finer tuning is a product decision.
nonisolated struct SoloSettings: Codable, Equatable {
    static let skillRange = 0 ... 10
    static let playerSkillRange = 1 ... 10
    static let defaultSkillLevel = 5

    /// Always inside `skillRange`.
    private(set) var skillLevel: Int

    /// Clamps to 0...10. Use `forPlayer(skillLevel:)` for anything a player typed or dragged.
    init(skillLevel: Int = SoloSettings.defaultSkillLevel) {
        self.skillLevel = min(max(skillLevel, Self.skillRange.lowerBound), Self.skillRange.upperBound)
    }

    /// Clamps to 1...10, because 0 is not offered to players.
    static func forPlayer(skillLevel: Int) -> SoloSettings {
        SoloSettings(skillLevel: min(max(skillLevel, playerSkillRange.lowerBound), playerSkillRange.upperBound))
    }

    var strategy: AIStrategy { skillLevel == 0 ? .dumbScan : .crissCross }

    /// Shown on the solo setup screen before the match starts (SOFT-009).
    var setupSummary: String {
        "\(strategy.displayName), skill level \(skillLevel) of \(Self.skillRange.upperBound)"
    }
}
