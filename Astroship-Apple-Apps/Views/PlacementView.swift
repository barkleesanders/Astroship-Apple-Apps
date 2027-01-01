//  PlacementView.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Manual ship placement (SOFT-013, INTE-007): pick a footprint (I, T, X, Y), rotate it, aim with a finger, an
//  Apple Pencil or a pointer, and lift to place. Seven ships, lengths 2 to 5. The rules come from PlacementModel
//  and GameState; this view only draws them. A random fleet is one tap away.

import SwiftUI

/** PlacementView lets the player place the seven ships by hand, or take a random fleet. */
struct PlacementView: View {
    @State private var model: PlacementModel
    @State private var layer = 0
    @State private var aim: GridPoint?
    @State private var message = "Aim, then lift to place the ship."
    @Environment(\.horizontalSizeClass) private var sizeClass

    let onDone: ([PlacedShipPlan]) -> Void

    init(playableDepth: Int = GRID_CONSTANTS.DEPTH, onDone: @escaping ([PlacedShipPlan]) -> Void) {
        _model = State(initialValue: PlacementModel(playableDepth: playableDepth))
        self.onDone = onDone
    }

    private var preview: Set<GridPoint> {
        guard let aim, let cells = model.preview(at: aim) else { return [] }
        return Set(cells)
    }

    var body: some View {
        VStack(spacing: 8) {
            Text(model.currentLength.map { "Ship \(model.plans.count + 1) of \(FleetSpec.lengths.count), length \($0)" }
                ?? "All ships placed")
                .font(.headline)
                .foregroundStyle(.white)
            Text(message)
                .font(.callout)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("placementMessage")

            if model.game.playableDepth > 1 {
                Picker("Layer", selection: $layer) {
                    ForEach(0 ..< model.game.playableDepth, id: \.self) { Text("Layer \($0 + 1)").tag($0) }
                }
                .pickerStyle(.segmented)
                .a11y(.layerPicker)
                .padding(.horizontal)
            }

            if model.shapes.count > 1 {
                Picker("Shape", selection: Binding(get: { model.shape }, set: { model.select($0) })) {
                    ForEach(model.shapes, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .a11y(.shapePicker)
                .padding(.horizontal)
            }

            GeometryReader { proxy in
                let cell = BoardView.cellSize(fitting: CGSize(width: proxy.size.width, height: proxy.size.height - 28))
                BoardView(
                    title: "My Fleet",
                    grid: model.game.myGrid,
                    layer: layer,
                    hidesShips: false,
                    cell: cell,
                    onTap: { place(at: $0) },
                    tapsAnyCell: true,
                    onAim: { aim = $0 },
                    highlight: preview,
                    ships: model.game.myShips
                )
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .padding(.horizontal)

            HStack {
                Button("Rotate") { model.rotate(); message = "Rotated. Orientation \(model.orientationIndex + 1) of \(model.orientations.count)." }
                    .a11y(.rotateShip)
                    .disabled(model.isComplete)
                Button("Undo") { if model.undo() { message = "Last ship taken back." } }
                    .a11y(.undoPlacement)
                    .disabled(model.plans.isEmpty)
                Button("Random") {
                    var random = SeededGenerator(seed: UInt64.random(in: .min ... .max))
                    model = PlacementModel.randomized(playableDepth: model.game.playableDepth, using: &random)
                    message = "A random fleet is placed. Press Done, or change it with Undo."
                }
                .a11y(.randomPlacement)
                Button("Done") { onDone(model.plans) }
                    .buttonStyle(.borderedProminent)
                    .a11y(.donePlacement)
                    .disabled(!model.isComplete)
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical, 8)
        .onChange(of: message) { _, text in
            AccessibilityNotification.Announcement(text).post()
        }
    }

    // Places the current ship with its corner at the cell that was played.
    private func place(at point: GridPoint) {
        do {
            try model.place(at: point)
            message = model.isComplete ? "All ships placed. Press Done." : "Placed. Next ship."
        } catch {
            message = error.localizedDescription
        }
    }
}
