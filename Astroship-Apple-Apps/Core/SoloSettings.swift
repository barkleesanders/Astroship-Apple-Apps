//  SoloSettings.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Pure Swift. The solo-match setup the player chooses before a match: the computer
//  opponent (strategy, skill level, personality) and whether the match is 2D only (SOFT-009, SOFT-018, SOFT-023).

import Foundation

/** The computer opponents a solo match can use. The basic ones are free (SOFT-025).
    - dumbScan and crissCross are the algorithms; aiCarey and aiBlaze are the history-trained personalities (SOFT-018);
      localModel is the on-device Apple Foundation Model opponent (SOFT-004 / SOFT-016).
*/
nonisolated enum AIStrategy: String, Codable, CaseIterable, Equatable {
    case dumbScan = "DumbScan"
    case crissCross = "CrissCross"
    case aiCarey = "AiCarey"
    case aiBlaze = "AiBlaze"
    case localModel = "LocalFoundationModel"

    /// The name shown on the solo setup screen and stored in a MatchRecord.
    var displayName: String { rawValue }

    /// Builds the opponent this strategy names.
    /// - Parameters:
    ///   - skillLevel: tunes CrissCross (D-03); the other opponents ignore it.
    ///   - history: finished matches the personalities learn from (SOFT-018); empty history plays like CrissCross.
    func makeAI(skillLevel: Int = SoloSettings.skillRange.upperBound,
                history: [MatchRecord] = []) -> any GameAI {
        switch self {
        case .dumbScan: DumbScanAI()
        case .crissCross: CrissCrossAI(skillLevel: skillLevel)
        case .aiCarey: AiCareyAI(heatmap: HistoryHeatmap(records: history))
        case .aiBlaze: AiBlazeAI(heatmap: HistoryHeatmap(records: history))
        case .localModel: LocalFoundationModelAI()
        }
    }
}

/// Who plays the computer side when the player picks something other than the skill-level opponent.
nonisolated enum OpponentChoice: String, Codable, CaseIterable, Equatable {
    /// Skill level decides: 0 plays DumbScan, 1 to 10 plays CrissCross (ASSUMED, D-03).
    case bySkillLevel = "Skill level"
    case carey = "AiCarey"
    case blaze = "AiBlaze"
    case onDeviceModel = "On-device model"
}

/** The player's solo choices.
    - skillLevel runs 0 to 10, default 5. 0 is reserved for debugging; the player is only offered 1 to 10 (SOFT-009).
    - ASSUMED (the PRD does not say what a level changes, D-03): level 0 plays DumbScan (SOFT-008 "for debugging"),
      every level 1 to 10 plays CrissCross (SOFT-007 "the default solo opponent"), and CrissCross errs less often
      the higher the level.
    - only2D plays the whole match in layer 0 (SOFT-023).
*/
nonisolated struct SoloSettings: Codable, Equatable, Hashable {
    static let skillRange = 0 ... 10
    static let playerSkillRange = 1 ... 10
    static let defaultSkillLevel = 5

    /// Always inside `skillRange`.
    private(set) var skillLevel: Int
    var opponent: OpponentChoice
    var only2D: Bool

    /// Clamps to 0...10. Use `forPlayer(skillLevel:)` for anything a player typed or dragged.
    init(skillLevel: Int = SoloSettings.defaultSkillLevel,
         opponent: OpponentChoice = .bySkillLevel,
         only2D: Bool = false) {
        self.skillLevel = min(max(skillLevel, Self.skillRange.lowerBound), Self.skillRange.upperBound)
        self.opponent = opponent
        self.only2D = only2D
    }

    /// Clamps to 1...10, because 0 is not offered to players.
    static func forPlayer(skillLevel: Int,
                          opponent: OpponentChoice = .bySkillLevel,
                          only2D: Bool = false) -> SoloSettings {
        SoloSettings(skillLevel: min(max(skillLevel, playerSkillRange.lowerBound), playerSkillRange.upperBound),
                     opponent: opponent,
                     only2D: only2D)
    }

    var strategy: AIStrategy {
        switch opponent {
        case .bySkillLevel: skillLevel == 0 ? .dumbScan : .crissCross
        case .carey: .aiCarey
        case .blaze: .aiBlaze
        case .onDeviceModel: .localModel
        }
    }

    /// Layers the match uses: 1 for a 2D-only match, otherwise the full depth.
    var playableDepth: Int { only2D ? GRID_CONSTANTS.ONLY_2D_DEPTH : GRID_CONSTANTS.DEPTH }

    /// Builds the opponent for this setup.
    func makeAI(history: [MatchRecord] = []) -> any GameAI {
        strategy.makeAI(skillLevel: skillLevel, history: history)
    }

    /// Shown on the solo setup screen before the match starts (SOFT-009).
    var setupSummary: String {
        let base = "\(strategy.displayName), skill level \(skillLevel) of \(Self.skillRange.upperBound)"
        return only2D ? base + ", 2D only" : base
    }
}
