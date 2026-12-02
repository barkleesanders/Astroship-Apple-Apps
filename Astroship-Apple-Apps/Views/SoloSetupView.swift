//  SoloSetupView.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Solo setup (SOFT-009): the player picks a skill level from 1 to 10 (default 5), and the screen shows the
//  chosen strategy name and skill level before the match starts. Basic AI is free (SOFT-025).

import SwiftUI

struct SoloSetupView: View {
    @State private var skillLevel = Double(SoloSettings.defaultSkillLevel)
    @State private var history = MatchHistory()
    @State private var historyError: String?

    private var settings: SoloSettings { .forPlayer(skillLevel: Int(skillLevel)) }

    var body: some View {
        Form {
            Section("Opponent") {
                Text(settings.setupSummary)
                    .font(.headline)
                    .accessibilityIdentifier("soloSetupSummary")
                Slider(
                    value: $skillLevel,
                    in: Double(SoloSettings.playerSkillRange.lowerBound) ... Double(SoloSettings.playerSkillRange.upperBound),
                    step: 1
                )
                .accessibilityLabel("Skill level")
                .accessibilityValue("\(settings.skillLevel) of \(SoloSettings.skillRange.upperBound)")
            }

            Section {
                NavigationLink("Start Match") {
                    SoloBattleView(settings: settings, onFinished: record)
                }
            }

            Section("Record") {
                Text("Wins \(history.wins), losses \(history.losses)")
                if let historyError {
                    Text(historyError).foregroundStyle(.red)
                }
                ForEach(history.records.suffix(5).reversed()) { record in
                    Text("\(record.outcome == .win ? "Win" : "Loss") vs \(record.strategy) \(record.skillLevel), \(record.shotCount) shots")
                }
            }
        }
        .navigationTitle("Play Solo")
        .onAppear(perform: reload)
    }

    private func reload() {
        do {
            history = try MatchHistoryStore.standard.load()
            historyError = nil
        } catch {
            historyError = "Match history could not be read: \(error.localizedDescription)"
        }
    }

    private func record(_ match: MatchRecord) {
        do {
            try MatchHistoryStore.standard.append(match)
        } catch {
            historyError = "Match history could not be saved: \(error.localizedDescription)"
        }
    }
}
