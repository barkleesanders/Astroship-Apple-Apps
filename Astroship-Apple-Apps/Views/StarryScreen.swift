//  StarryScreen.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  The dark starry look of every screen (ELEC-005): a black background with the starry image over it and a dark
//  colour scheme, whatever the system appearance is, so a dark screen saves power on OLED displays. When the
//  device runs hot (ELEC-006) the image is dropped and the background is plain black.

import SwiftUI

/** Puts the starry background behind a screen and forces the dark appearance.
*/
struct StarryScreen: ViewModifier {
    @ObservedObject private var thermal = ThermalMonitor.shared

    /// Draws the content over the dark starry background.
    func body(content: Content) -> some View {
        content
            .preferredColorScheme(.dark)
            // The background must not take part in layout: a scaledToFill image is wider than the screen and,
            // as a ZStack child, stretched the whole view past both edges (found by running it on the simulator).
            .background {
                Color.black
                    .overlay {
                        if thermal.level.showsBackgroundImage {
                            Image("StarryBackground").resizable().scaledToFill()
                        }
                    }
                    .clipped()
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            }
    }
}

extension View {
    /// Dark appearance with the starry background (ELEC-005).
    func starryScreen() -> some View {
        modifier(StarryScreen())
    }
}

extension View {
    /// Lets the starry background show through a Form or List. tvOS has no such modifier and draws its own backdrop.
    @ViewBuilder
    func hidingListBackground() -> some View {
        #if os(tvOS)
        self
        #else
        scrollContentBackground(.hidden)
        #endif
    }
}
