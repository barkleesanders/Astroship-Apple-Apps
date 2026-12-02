//  ThermalMonitor.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Keeps the app inside the device's thermal envelope (ELEC-006) by doing less when the system says it is
//  getting hot: at serious the animations and the starry background image stop, at critical only the flat board
//  is drawn. The game rules never change. Whether a 30-minute match actually stays cool is a device measurement
//  (UNMEASURED here); this is the code that reacts to the system's own thermal state.

import Combine
import Foundation

/** How much decoration the screens may draw.
*/
nonisolated enum EffectsLevel: Int, Comparable, Equatable {
    // Everything: animation, the starry background image.
    case full
    // No animation (the system asked us to cool down, or Low Power Mode is on).
    case reduced
    // No animation and no background image: the flat board only.
    case minimal

    /// Orders levels from full to minimal.
    static func < (lhs: EffectsLevel, rhs: EffectsLevel) -> Bool { lhs.rawValue < rhs.rawValue }

    var animationsEnabled: Bool { self == .full }
    var showsBackgroundImage: Bool { self != .minimal }
}

/** The mapping from the system's thermal state to an effects level.
*/
nonisolated enum ThermalPolicy {
    /// nominal and fair keep everything, serious drops animation, critical drops decoration as well.
    /// Low Power Mode asks for at least `.reduced`.
    static func level(for state: ProcessInfo.ThermalState, lowPowerMode: Bool = false) -> EffectsLevel {
        let thermal: EffectsLevel
        switch state {
        case .nominal, .fair: thermal = .full
        case .serious: thermal = .reduced
        case .critical: thermal = .minimal
        @unknown default: thermal = .reduced
        }
        return lowPowerMode ? max(thermal, .reduced) : thermal
    }

    /// The state as a word, for logs.
    static func name(of state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: "nominal"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        @unknown default: "unknown"
        }
    }
}

/** Watches the thermal state and publishes the effects level the screens obey.
*/
@MainActor
final class ThermalMonitor: ObservableObject {
    static let shared = ThermalMonitor()

    @Published private(set) var level: EffectsLevel = .full

    private let thermalState: () -> ProcessInfo.ThermalState
    private let lowPowerMode: () -> Bool
    private var observer: (any NSObjectProtocol)?

    // - Parameters:
    //   - thermalState / lowPowerMode: where the readings come from; a test injects its own.
    //   - center: where the system posts thermal changes; a test injects its own.
    init(thermalState: @escaping () -> ProcessInfo.ThermalState = { ProcessInfo.processInfo.thermalState },
         lowPowerMode: @escaping () -> Bool = { ProcessInfo.processInfo.isLowPowerModeEnabled },
         center: NotificationCenter = .default) {
        self.thermalState = thermalState
        self.lowPowerMode = lowPowerMode
        level = ThermalPolicy.level(for: thermalState(), lowPowerMode: lowPowerMode())
        observer = center.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification,
                                      object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    /// Re-reads the thermal state.
    func refresh() {
        level = ThermalPolicy.level(for: thermalState(), lowPowerMode: lowPowerMode())
    }
}
