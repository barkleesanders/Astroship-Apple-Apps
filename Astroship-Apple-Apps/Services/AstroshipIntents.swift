//  AstroshipIntents.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Siri and Shortcuts voice play through AppIntents (INTE-002, INTE-010). "Start an Astroship solo match" opens
//  a match; "Fire at row 3 column 4 in Astroship" calls a shot; "Astroship status" reads the newest result.
//  Every intent turns what was said into a VoiceCommand and runs it through the VoiceCommandReceiver seam
//  (INTE-009), so the spoken answers are exactly the same sentences the screen shows. Rows, columns and layers
//  are counted from 1, the way a person says them (D-04).

import AppIntents

/** Opens a new solo match at a chosen skill level.
*/
struct StartSoloMatchIntent: AppIntent {
    nonisolated static var title: LocalizedStringResource { "Start a Solo Match" }
    nonisolated static var description: IntentDescription {
        IntentDescription("Starts a solo Astroship match against the computer.")
    }
    nonisolated static var openAppWhenRun: Bool { true }

    @Parameter(title: "Skill level", default: 5, inclusiveRange: (1, 10))
    var skillLevel: Int

    /// Asks the lobby to open a solo match at the chosen skill level.
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let settings = SoloSettings.forPlayer(skillLevel: skillLevel)
        SoloSession.shared.requestedSettings = settings
        return .result(dialog: "Starting a solo match at skill level \(settings.skillLevel). Place your fleet, then say start battle.")
    }
}

/** Fires at one cell of the match on screen.
*/
struct FireAtCellIntent: AppIntent {
    nonisolated static var title: LocalizedStringResource { "Fire at a Cell" }
    nonisolated static var description: IntentDescription {
        IntentDescription("Fires at a cell of the Astroship match you are playing. Rows, columns and layers start at 1.")
    }
    nonisolated static var openAppWhenRun: Bool { false }

    @Parameter(title: "Row", inclusiveRange: (1, 10))
    var row: Int

    @Parameter(title: "Column", inclusiveRange: (1, 14))
    var column: Int

    @Parameter(title: "Layer", default: 1, inclusiveRange: (1, 4))
    var layer: Int

    /// Fires at the cell that was spoken, through the VoiceCommand seam.
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let outcome = SoloSession.shared.handle(.fire(row: row, column: column, layer: layer))
        return .result(dialog: IntentDialog(stringLiteral: outcome.spoken))
    }
}

/** Starts the battle once the fleet is placed.
*/
struct StartBattleIntent: AppIntent {
    nonisolated static var title: LocalizedStringResource { "Start the Battle" }
    nonisolated static var openAppWhenRun: Bool { false }

    /// Starts the battle through the VoiceCommand seam.
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: IntentDialog(stringLiteral: SoloSession.shared.handle(.startBattle).spoken))
    }
}

/** Reads the newest event and whose turn it is.
*/
struct MatchStatusIntent: AppIntent {
    nonisolated static var title: LocalizedStringResource { "Match Status" }
    nonisolated static var openAppWhenRun: Bool { false }

    /// Reads the match status through the VoiceCommand seam.
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: IntentDialog(stringLiteral: SoloSession.shared.handle(.status).spoken))
    }
}

/** The phrases Siri recognises without any setup by the player.
*/
struct AstroshipShortcuts: AppShortcutsProvider {
    nonisolated static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartSoloMatchIntent(), phrases: ["Start a solo match in \(.applicationName)"],
                    shortTitle: "Solo Match", systemImageName: "play.circle")
        AppShortcut(intent: FireAtCellIntent(), phrases: ["Fire in \(.applicationName)"],
                    shortTitle: "Fire", systemImageName: "scope")
        AppShortcut(intent: StartBattleIntent(), phrases: ["Start the battle in \(.applicationName)"],
                    shortTitle: "Start Battle", systemImageName: "flag")
        AppShortcut(intent: MatchStatusIntent(), phrases: ["\(.applicationName) status"],
                    shortTitle: "Status", systemImageName: "text.bubble")
    }
}
