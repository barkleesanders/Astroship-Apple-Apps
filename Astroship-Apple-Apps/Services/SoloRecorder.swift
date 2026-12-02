//  SoloRecorder.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  What happens when a solo match ends, in one place, whichever screen the match was on (SOFT-021, SOFT-019,
//  SYSA-004): the record joins the history, progress is updated (the first victory unlocks friend invites), and
//  the result goes to Game Center. Every failure is returned as text instead of being swallowed.

import Foundation

/** SoloRecorder does everything that follows a finished solo match: history, progress, unlocks and Game Center. */
@MainActor
enum SoloRecorder {
    /// Records a finished match. Returns messages for anything that failed; empty when all went well.
    /// The Game Center report runs afterwards in the background and is best effort (it needs a signed-in player).
    @discardableResult
    static func record(_ match: MatchRecord,
                       history: MatchHistoryStore = .standard,
                       progress: PlayerProgressStore = .standard,
                       reporter: any GameCenterReporting = GameKitReporter()) -> [String] {
        var problems: [String] = []
        do {
            try history.append(match)
        } catch {
            problems.append("Match history could not be saved: \(error.localizedDescription)")
        }
        do {
            let (updated, _) = try progress.record(match.outcome)
            Task { _ = await reportToGameCenter(match, progress: updated, using: reporter) }
        } catch {
            problems.append("Progress could not be saved: \(error.localizedDescription)")
        }
        return problems
    }
}
