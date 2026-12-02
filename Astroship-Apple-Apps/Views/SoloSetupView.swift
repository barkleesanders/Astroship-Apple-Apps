//  SoloSetupView.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Solo setup (SOFT-009): the player picks a skill level from 1 to 10 (default 5), an opponent (skill level, AiCarey,
//  AiBlaze or the on-device model), and 2D-only play (SOFT-023). The screen shows the chosen strategy name and skill
//  level before the match starts. Basic AI is free (SOFT-025).

import SwiftUI

/** SoloSetupView lets the player choose the opponent, skill level and 2D-only play before a solo match. */
struct SoloSetupView: View {
    @State private var skillLevel = Double(SoloSettings.defaultSkillLevel)
    @State private var opponent = OpponentChoice.bySkillLevel
    @State private var only2D = false
    @State private var history = MatchHistory()
    @State private var progress = PlayerProgress()
    @State private var problem: String?

    private var settings: SoloSettings {
        .forPlayer(skillLevel: Int(skillLevel), opponent: opponent, only2D: only2D)
    }

    var body: some View {
        Form {
            Section("Opponent") {
                Text(settings.setupSummary)
                    .font(.headline)
                    .accessibilityIdentifier("soloSetupSummary")
                Picker("Opponent", selection: $opponent) {
                    ForEach(OpponentChoice.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .a11y(.opponentPicker)
                #if os(tvOS)
                Picker("Skill level", selection: Binding(get: { Int(skillLevel) }, set: { skillLevel = Double($0) })) {
                    ForEach(SoloSettings.playerSkillRange, id: \.self) { Text("\($0)").tag($0) }
                }
                .a11y(.skillLevel)
                #else
                Slider(
                    value: $skillLevel,
                    in: Double(SoloSettings.playerSkillRange.lowerBound) ... Double(SoloSettings.playerSkillRange.upperBound),
                    step: 1
                )
                .accessibilityLabel("Skill level")
                .accessibilityValue("\(settings.skillLevel) of \(SoloSettings.skillRange.upperBound)")
                .accessibilityHint(A11yControl.skillLevel.hint)
                #endif
                Toggle("2D only", isOn: $only2D)
                    .a11y(.only2DToggle)
            }

            Section {
                NavigationLink("Start Match", value: Route.solo(settings))
                    .a11y(.startMatch)
            }

            Section("Record") {
                Text("Wins \(history.wins), losses \(history.losses)")
                if let problem {
                    Text(problem).foregroundStyle(.red)
                }
                ForEach(history.records.suffix(5).reversed()) { record in
                    Text("\(record.outcome == .win ? "Win" : "Loss") vs \(record.strategy) \(record.skillLevel), \(record.shotCount) shots")
                }
                NavigationLink("Match History", value: Route.history)
                    .a11y(.matchHistory)
            }
        }
        .hidingListBackground()
        .starryScreen()
        .navigationTitle("Play Solo")
        .onAppear(perform: reload)
    }

    private func reload() {
        do {
            history = try MatchHistoryStore.standard.load()
            progress = try PlayerProgressStore.standard.load()
            problem = nil
        } catch {
            problem = "Match history could not be read: \(error.localizedDescription)"
        }
    }
}

/** Where the lobby's navigation stack can go.
*/
enum Route: Hashable {
    case setup
    case solo(SoloSettings)
    case resume
    case history
    case online
}
