//  MyApp.swift
//
//  Created by Blaze Sanders on 2026-11-06
//  For support email dev@astroship.store at Sol-X LLC
//
//  The app entry point. The root view starts Game Center authentication and presents the sign-in sheet when GameKit
//  asks for it (INTE-011); without it MatchMaking can never find an opponent. The shortcuts provider makes the
//  Siri phrases of INTE-002 / INTE-010 available.

import SwiftUI

/** MyApp is the app entry point: one window that shows the lobby in the dark starry look. */
@main struct MyApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .gameCenterConnection()
                .preferredColorScheme(.dark)
        }
    }
}
