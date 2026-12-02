//  PlatformController.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Game Center hands us a UIViewController on iOS / visionOS and an NSViewController on macOS.
//  This file is the one place that knows the difference, so GameCenterSDK and MatchMaking build on
//  every platform the project declares (MECH-001 lists macOS 27+).

import SwiftUI

#if canImport(UIKit)
import UIKit

typealias PlatformViewController = UIViewController

/** Shows a view controller that GameKit created, unchanged.
*/
struct PlatformControllerHost<Controller: PlatformViewController>: UIViewControllerRepresentable {
    let controller: Controller

    /// Returns the controller GameKit created, unchanged.
    func makeUIViewController(context: Context) -> Controller { controller }
    /// Nothing to update: the controller is not ours.
    func updateUIViewController(_ uiViewController: Controller, context: Context) {}
}
#elseif canImport(AppKit)
import AppKit

typealias PlatformViewController = NSViewController

/** Shows a view controller that GameKit created, unchanged.
*/
struct PlatformControllerHost<Controller: PlatformViewController>: NSViewControllerRepresentable {
    let controller: Controller

    /// Returns the controller GameKit created, unchanged.
    func makeNSViewController(context: Context) -> Controller { controller }
    /// Nothing to update: the controller is not ours.
    func updateNSViewController(_ nsViewController: Controller, context: Context) {}
}
#endif
