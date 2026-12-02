//  SoloBattleView.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  A solo match on the real game rules: shuffle a fleet, start the battle, fire at the hunt grid, the computer
//  answers. INTE-008: in landscape the two panes sit side by side (my fleet, the hunt); otherwise they stack.
//  INTE-005 / SOFT-022: every shot and result is shown as text on screen and also announced to VoiceOver.

import SwiftUI

struct SoloBattleView: View {
    @StateObject private var match: SoloMatch
    @State private var layer = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(settings: SoloSettings, onFinished: @escaping (MatchRecord) -> Void) {
        _match = StateObject(wrappedValue: SoloMatch(settings: settings, onFinished: onFinished))
    }

    var body: some View {
        ZStack {
            Image("StarryBackground")
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text(match.lastEvent)
                    .font(.callout)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                    .accessibilityIdentifier("soloEvent")

                Picker("Layer", selection: $layer) {
                    ForEach(0 ..< GRID_CONSTANTS.DEPTH, id: \.self) { Text("Layer \($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                GeometryReader { proxy in
                    let layout = proxy.size.width > proxy.size.height
                        ? AnyLayout(HStackLayout(spacing: 12))
                        : AnyLayout(VStackLayout(spacing: 12))
                    layout {
                        BoardView(title: "My Fleet", grid: match.game.myGrid, layer: layer, hidesShips: false)
                        BoardView(
                            title: "Hunt",
                            grid: match.game.opponentGrid,
                            layer: layer,
                            hidesShips: true,
                            onTap: match.game.phase == .battle && match.game.currentTurn == .me ? { match.playerFire(at: $0) } : nil
                        )
                    }
                    .padding(.horizontal)
                }

                controls
            }
            .padding(.vertical, 8)
        }
        .navigationTitle("Solo")
        .onAppear {
            if match.game.myShips.isEmpty { match.shuffleFleets() }
        }
        .onChange(of: match.lastEvent) { _, event in
            AccessibilityNotification.Announcement(event).post()
        }
        .animation(reduceMotion ? nil : .default, value: match.game)
    }

    @ViewBuilder
    private var controls: some View {
        switch match.game.phase {
        case .placement:
            HStack {
                Button("Shuffle Fleet") { match.shuffleFleets() }
                    .buttonStyle(.bordered)
                Button("Start Battle") { match.startBattle() }
                    .buttonStyle(.borderedProminent)
            }
        case .battle:
            Text(match.isAIThinking ? "Computer is aiming…" : "Your shot")
                .foregroundStyle(.white)
        case .over:
            Button("Play Again") { match.shuffleFleets() }
                .buttonStyle(.borderedProminent)
        }
    }
}
