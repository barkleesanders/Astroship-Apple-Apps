//  MatchHistoryView.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Every finished solo match with the user's own comment on it (SOFT-005, SOFT-021). Comments are saved as they
//  are edited, so the audit trail for a failure found during qualification keeps its notes.

import SwiftUI

/** MatchHistoryView lists finished solo matches and lets the player comment on each. */
struct MatchHistoryView: View {
    @State private var history = MatchHistory()
    @State private var problem: String?

    var body: some View {
        List {
            if let problem {
                Text(problem).foregroundStyle(.red)
            }
            if history.records.isEmpty {
                Text("No matches yet.")
            }
            ForEach(history.records.reversed()) { record in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(record.outcome == .win ? "Win" : "Loss") vs \(record.strategy) \(record.skillLevel), \(record.shotCount) shots")
                        .font(.headline)
                    Text(record.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                    TextField("Comment", text: Binding(
                        get: { record.comment ?? "" },
                        set: { save($0, for: record.id) }
                    ), axis: .vertical)
                    .a11y(.commentField)
                }
            }
            #if DEBUG
            Button("Load sample history") { loadSamples() }
                .a11y(.loadSampleHistory)
            #endif
        }
        .hidingListBackground()
        .starryScreen()
        .navigationTitle("Match History")
        .onAppear(perform: reload)
    }

    private func reload() {
        do {
            history = try MatchHistoryStore.standard.load()
            problem = nil
        } catch {
            problem = "Match history could not be read: \(error.localizedDescription)"
        }
    }

    // Writes one comment to disk and refreshes the list.
    private func save(_ text: String, for id: MatchRecord.ID) {
        history.setComment(text, for: id)
        do {
            try MatchHistoryStore.standard.setComment(text, for: id)
        } catch {
            problem = "The comment could not be saved: \(error.localizedDescription)"
        }
    }

    // Debug only: adds the deterministic historical test data (SOFT-005).
    private func loadSamples() {
        do {
            var all = try MatchHistoryStore.standard.load()
            for record in HistoricalTestData.records() where !all.records.contains(where: { $0.id == record.id }) {
                all.add(record)
            }
            try MatchHistoryStore.standard.save(all)
            reload()
        } catch {
            problem = "Sample history could not be saved: \(error.localizedDescription)"
        }
    }
}
