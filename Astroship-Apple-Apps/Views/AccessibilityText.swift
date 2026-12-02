//  AccessibilityText.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Every interactive control of the app has a VoiceOver label AND a hint (INTE-004). They are listed here once,
//  so the words are consistent, reviewable in one place, and testable: AccessibilityTests walks every case, and
//  a source scan checks that each Button, Picker, Toggle, Slider and NavigationLink in Views/ applies `.a11y(_:)`.

import SwiftUI

/** Each interactive control, with what VoiceOver says for it and what activating it does.
    - Labels are short names; hints say what happens. A hint never repeats the label.
*/
enum A11yControl: CaseIterable {
    case playSolo, resumeMatch, findOpponent, leaveMatch, tryAgain, inviteFriend
    case startOnline, startMatch, skillLevel, opponentPicker, only2DToggle, layerPicker
    case shuffleFleet, placeByHand, startBattle, playAgain, surrender
    case shapePicker, rotateShip, undoPlacement, randomPlacement, donePlacement
    case commentField, matchHistory, loadSampleHistory, exportEnergyLog, closeSheet

    var label: String {
        switch self {
        case .playSolo: "Play Solo"
        case .resumeMatch: "Resume match"
        case .findOpponent: "Find Opponent"
        case .leaveMatch: "Leave Match"
        case .tryAgain: "Try again"
        case .inviteFriend: "Invite a friend"
        case .startOnline: "Start online match"
        case .startMatch: "Start Match"
        case .skillLevel: "Skill level"
        case .opponentPicker: "Opponent"
        case .only2DToggle: "2D only"
        case .layerPicker: "Layer"
        case .shuffleFleet: "Shuffle Fleet"
        case .placeByHand: "Place by hand"
        case .startBattle: "Start Battle"
        case .playAgain: "Play Again"
        case .surrender: "Surrender"
        case .shapePicker: "Ship shape"
        case .rotateShip: "Rotate ship"
        case .undoPlacement: "Undo"
        case .randomPlacement: "Random fleet"
        case .donePlacement: "Done"
        case .commentField: "Match comment"
        case .matchHistory: "Match history"
        case .loadSampleHistory: "Load sample history"
        case .exportEnergyLog: "Export energy log"
        case .closeSheet: "Close"
        }
    }

    var hint: String {
        switch self {
        case .playSolo: "Opens the solo match setup."
        case .resumeMatch: "Carries on the match you left unfinished."
        case .findOpponent: "Opens Game Center to find a person to play online."
        case .leaveMatch: "Disconnects from the online match."
        case .tryAgain: "Tries to sign in to Game Center again."
        case .inviteFriend: "Opens Game Center so you can invite a friend. Unlocked by your first solo victory."
        case .startOnline: "Begins placing your fleet for the online match."
        case .startMatch: "Starts a solo match with these settings."
        case .skillLevel: "Swipe up or down to change how well the computer plays, from 1 to 10."
        case .opponentPicker: "Chooses who plays the computer side."
        case .only2DToggle: "Plays on a single flat layer instead of four."
        case .layerPicker: "Chooses which of the four depth layers is shown."
        case .shuffleFleet: "Places a new random fleet for both sides."
        case .placeByHand: "Lets you choose where each of your seven ships goes."
        case .startBattle: "Ends placement and begins firing."
        case .playAgain: "Sets up a new match."
        case .surrender: "Gives up this match."
        case .shapePicker: "Chooses the footprint of the ship you are placing."
        case .rotateShip: "Turns the ship to its next orientation."
        case .undoPlacement: "Takes back the last ship you placed."
        case .randomPlacement: "Places all seven ships at random."
        case .donePlacement: "Confirms your fleet. Available when all seven ships are placed."
        case .commentField: "Edit a note about this match."
        case .matchHistory: "Shows every finished solo match."
        case .loadSampleHistory: "Adds deterministic test matches to the history."
        case .exportEnergyLog: "Shares a CSV of thermal and processor samples."
        case .closeSheet: "Dismisses this screen."
        }
    }
}

extension View {
    /// Gives a control its VoiceOver label and hint from the catalog.
    func a11y(_ control: A11yControl) -> some View {
        accessibilityLabel(control.label).accessibilityHint(control.hint)
    }
}
