//  SoloBattleView.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  A solo match on the real game rules: shuffle or hand-place a fleet, start the battle, fire at the hunt grid,
//  the computer answers. INTE-008: the two panes sit side by side or stacked depending on the space and size class.
//  INTE-005 / SOFT-022: every shot and result is shown as text on screen and also announced to VoiceOver.
//  ELEC-010: the match is saved after every move and resumed after a relaunch.

import os
import SwiftUI

/** SoloBattleView is the solo match screen: placement, then firing at the computer. */
struct SoloBattleView: View {
    @StateObject private var match: SoloMatch
    @State private var layer = 0
    @State private var showsPlacement = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var thermal = ThermalMonitor.shared

    private static let log = Logger(subsystem: "store.astroship", category: "solo-match")

    // - Parameters:
    //   - restoring: a saved match to carry on with (ELEC-010).
    //   - history: past matches AiCarey and AiBlaze learn from (SOFT-018).
    init(settings: SoloSettings,
         restoring snapshot: SoloMatchSnapshot? = nil,
         history: [MatchRecord] = []) {
        let store = SoloMatchStore.standard
        _match = StateObject(wrappedValue: SoloMatch(
            settings: settings,
            history: history,
            restoring: snapshot,
            onChange: { snapshot in
                if let snapshot {
                    do { try store.save(snapshot) } catch { Self.log.error("Could not save the solo match: \(error.localizedDescription)") }
                } else {
                    store.clear()
                }
            },
            onFinished: { record in SoloRecorder.record(record) }
        ))
    }

    var body: some View {
        VStack(spacing: 8) {
            Text(match.lastEvent)
                .font(.callout)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
                .accessibilityIdentifier("soloEvent")

            if match.settings.playableDepth > 1 {
                Picker("Layer", selection: $layer) {
                    ForEach(0 ..< match.settings.playableDepth, id: \.self) { Text("Layer \($0 + 1)").tag($0) }
                }
                .pickerStyle(.segmented)
                .a11y(.layerPicker)
                .padding(.horizontal)
            }

            GeometryReader { proxy in
                boards(in: proxy.size)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .padding(.horizontal)

            controls
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .starryScreen()
        .navigationTitle("Solo")
        #if os(iOS) || os(visionOS)
        .toolbarColorScheme(.dark, for: .navigationBar)
        #endif
        .onAppear {
            SoloSession.shared.activeMatch = match
            if match.game.myShips.isEmpty { match.shuffleFleets() }
            match.resume()
        }
        .onDisappear {
            if SoloSession.shared.activeMatch === match { SoloSession.shared.activeMatch = nil }
        }
        .onChange(of: match.lastEvent) { _, event in
            AccessibilityNotification.Announcement(event).post()
        }
        .onChange(of: scenePhase) { _, phase in
            // The match is already saved after every move; this also saves when the app is about to be suspended.
            if phase != .active, !match.game.isGameOver { try? SoloMatchStore.standard.save(match.snapshot) }
        }
        .animation(reduceMotion || !thermal.level.animationsEnabled ? nil : .default, value: match.game)
        .sheet(isPresented: $showsPlacement) {
            NavigationStack {
                PlacementView(playableDepth: match.settings.playableDepth) { plans in
                    match.adoptFleet(plans)
                    showsPlacement = false
                }
                .starryScreen()
                .navigationTitle("Place Your Fleet")
                #if os(iOS) || os(visionOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { showsPlacement = false }.a11y(.closeSheet)
                    }
                }
            }
        }
    }

    // Two panes: side by side when the space allows, stacked otherwise (INTE-008, D-06).
    // Each pane's cell size is measured from the space it really gets.
    @ViewBuilder
    private func boards(in size: CGSize) -> some View {
        let gap: CGFloat = 12
        let titleHeight: CGFloat = 28
        let sideBySide = BoardGeometry.arrangement(size: size, horizontalCompact: sizeClass == .compact) == .sideBySide
        let pane = sideBySide
            ? CGSize(width: (size.width - gap) / 2, height: size.height - titleHeight)
            : CGSize(width: size.width, height: (size.height - gap) / 2 - titleHeight)
        let cell = BoardView.cellSize(fitting: pane)
        let layout = sideBySide ? AnyLayout(HStackLayout(spacing: gap)) : AnyLayout(VStackLayout(spacing: gap))
        layout {
            BoardView(title: "My Fleet", grid: match.game.myGrid, layer: layer, hidesShips: false, cell: cell, ships: match.game.myShips)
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
                    .a11y(.shuffleFleet)
                Button("Place by hand") { showsPlacement = true }
                    .buttonStyle(.bordered)
                    .a11y(.placeByHand)
                Button("Start Battle") { match.startBattle() }
                    .buttonStyle(.borderedProminent)
                    .a11y(.startBattle)
            }
        case .battle:
            Text(match.isAIThinking ? "Computer is aiming…" : "Your shot")
                .foregroundStyle(.white)
        case .over:
            Button("Play Again") { match.shuffleFleets() }
                .buttonStyle(.borderedProminent)
                .a11y(.playAgain)
        }
    }
}
