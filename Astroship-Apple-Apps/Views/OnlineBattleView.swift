//  OnlineBattleView.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  The online match screen (SOFT-003, INTE-012): place a fleet, commit to it, trade shots with the connected
//  Game Center opponent, and see at the end whether every answer was proven honest (DECISIONS D-02).

import SwiftUI

/** OnlineBattleView shows the online match, or says there is none. */
struct OnlineBattleView: View {
    @ObservedObject private var session = GameSession.shared
    @ObservedObject private var matchmaking = MatchMaking.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let online = session.online {
                OnlineMatchContent(online: online, onLeave: leave)
            } else {
                Text(session.lastError ?? "There is no online match.")
                    .foregroundStyle(.white)
            }
        }
        .starryScreen()
        .navigationTitle("Online")
        .onDisappear { session.endOnlineMatch() }
    }

    private func leave() {
        matchmaking.leaveMatch()
        session.endOnlineMatch()
        dismiss()
    }
}

/** The content of an online match, split out so it can observe the OnlineMatch itself.
*/
private struct OnlineMatchContent: View {
    @ObservedObject var online: OnlineMatch
    let onLeave: () -> Void
    @State private var layer = 0
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        VStack(spacing: 8) {
            Text(online.lastEvent)
                .font(.callout)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
                .accessibilityIdentifier("onlineEvent")

            if online.stage == .placing {
                PlacementView { online.commit(fleet: $0) }
            } else {
                Picker("Layer", selection: $layer) {
                    ForEach(0 ..< online.game.playableDepth, id: \.self) { Text("Layer \($0 + 1)").tag($0) }
                }
                .pickerStyle(.segmented)
                .a11y(.layerPicker)
                .padding(.horizontal)

                GeometryReader { proxy in
                    boards(in: proxy.size)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
                .padding(.horizontal)
            }

            if case let .finished(result) = online.stage {
                Text(summary(of: result)).foregroundStyle(.white).multilineTextAlignment(.center)
            }

            HStack {
                if online.stage == .battle {
                    Button("Surrender", role: .destructive) { online.surrender() }
                        .a11y(.surrender)
                }
                Button("Leave Match", role: .destructive) { onLeave() }
                    .a11y(.leaveMatch)
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical, 8)
        .onChange(of: online.lastEvent) { _, event in
            AccessibilityNotification.Announcement(event).post()
        }
    }

    @ViewBuilder
    private func boards(in size: CGSize) -> some View {
        let gap: CGFloat = 12
        let sideBySide = BoardGeometry.arrangement(size: size, horizontalCompact: sizeClass == .compact) == .sideBySide
        let pane = sideBySide
            ? CGSize(width: (size.width - gap) / 2, height: size.height - 28)
            : CGSize(width: size.width, height: (size.height - gap) / 2 - 28)
        let cell = BoardView.cellSize(fitting: pane)
        let layout = sideBySide ? AnyLayout(HStackLayout(spacing: gap)) : AnyLayout(VStackLayout(spacing: gap))
        layout {
            BoardView(title: "My Fleet", grid: online.game.myGrid, layer: layer, hidesShips: false, cell: cell, ships: online.game.myShips)
            BoardView(
                title: "Hunt",
                grid: online.game.opponentGrid,
                layer: layer,
                hidesShips: true,
                cell: cell,
                onTap: online.stage == .battle && online.game.currentTurn == .me ? { online.fire(at: $0) } : nil
            )
        }
    }

    private func summary(of result: OnlineResult) -> String {
        switch result {
        case let .verified(winner): winner == .me ? "You won. The match was verified." : "You lost. The match was verified."
        case let .surrendered(winner): winner == .me ? "Your opponent surrendered." : "You surrendered."
        case let .cheatingDetected(reason): "The match was stopped. \(reason)"
        case .disconnected: "Your opponent disconnected."
        }
    }
}
