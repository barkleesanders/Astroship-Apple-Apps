//  SoloSession.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  The one place the rest of the app (Siri shortcuts, the lobby) can find the solo match on screen and ask for
//  a new one (INTE-002, INTE-009, INTE-010). A view registers its match here; an App Intent reads it.

import Combine
import Foundation

/** SoloSession is where Siri and the lobby find the solo match on screen. */
@MainActor
final class SoloSession: ObservableObject {
    static let shared = SoloSession()

    // The solo match on screen, if any. Set by SoloBattleView while it is visible.
    @Published var activeMatch: SoloMatch?
    // A match somebody asked for (a Siri shortcut); the lobby opens it and clears this.
    @Published var requestedSettings: SoloSettings?

    /// Runs a spoken command on the match on screen, or explains that there is none.
    func handle(_ command: VoiceCommand) -> VoiceCommandOutcome {
        guard let activeMatch else {
            return VoiceCommandOutcome(accepted: false, spoken: "There is no solo match open. Say start a solo match first.")
        }
        return activeMatch.handle(command)
    }
}
