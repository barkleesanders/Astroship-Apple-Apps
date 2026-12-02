//  BuildEnvironment.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Debug builds sign in to Game Center with a sandbox tester account, never a real Apple ID (INTE-011).
//  The sandbox note is only shown in debug builds, and the build configuration is the single thing that decides.

import Foundation

/** BuildEnvironment tells the code which build configuration it was compiled as. */
nonisolated enum BuildEnvironment {
    // True when compiled with the Debug configuration.
    static var isDebugBuild: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    /// The Game Center sign-in instruction for a build configuration. A debug build must be told to use a
    /// sandbox tester account; a release build never mentions one.
    static func signInInstruction(debug: Bool) -> String {
        debug
            ? "Tap Try again and sign in with a sandbox tester account when the Game Center prompt appears. Never use a real Apple ID in a debug build."
            : "Tap Try again and sign in to Game Center."
    }

    // The instruction for the configuration this build was made with.
    static var signInInstruction: String { signInInstruction(debug: isDebugBuild) }
}
