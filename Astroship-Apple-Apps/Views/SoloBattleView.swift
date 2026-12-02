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
                boards(in: proxy.size)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .padding(.horizontal)

            controls
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The background must not take part in layout: a scaledToFill image is wider than the screen and,
        // as a ZStack child, stretched the whole view past both edges (found by running it on the simulator).
        .background {
            Color.black
                .overlay { Image("StarryBackground").resizable().scaledToFill() }
                .clipped()
                .ignoresSafeArea()
                .accessibilityHidden(true)
        }
        .navigationTitle("Solo")
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onAppear {
            if match.game.myShips.isEmpty { match.shuffleFleets() }
        }
        .onChange(of: match.lastEvent) { _, event in
            AccessibilityNotification.Announcement(event).post()
        }
        .animation(reduceMotion ? nil : .default, value: match.game)
    }

    /// Two panes: side by side when the space is wider than tall (the Duo in landscape), stacked otherwise.
    /// Each pane's cell size is measured from the space it really gets (INTE-008).
    @ViewBuilder
    private func boards(in size: CGSize) -> some View {
        let gap: CGFloat = 12
        let titleHeight: CGFloat = 28
        let sideBySide = size.width > size.height
        let pane = sideBySide
            ? CGSize(width: (size.width - gap) / 2, height: size.height - titleHeight)
            : CGSize(width: size.width, height: (size.height - gap) / 2 - titleHeight)
        let cell = BoardView.cellSize(fitting: pane)
        let layout = sideBySide ? AnyLayout(HStackLayout(spacing: gap)) : AnyLayout(VStackLayout(spacing: gap))
        layout {
            BoardView(title: "My Fleet", grid: match.game.myGrid, layer: layer, hidesShips: false, cell: cell)
            BoardView(
                title: "Hunt",
                grid: match.game.opponentGrid,
                layer: layer,
                hidesShips: true,
                cell: cell,
                onTap: match.game.phase == .battle && match.game.currentTurn == .me ? { match.playerFire(at: $0) } : nil
            )
        }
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
