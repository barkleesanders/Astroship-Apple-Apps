//  EnergyLog.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Samples what an iPhone exposes about a running match (thermal state, Low Power Mode, CPU time, memory) once a
//  second and exports it as CSV (ELEC-001, ELEC-002). IMPORTANT: this is not a wattage meter. The 5 W / 7 W limits
//  of ELEC-001 are measured with Xcode Instruments' Energy Log on a physical iPhone over 30 minutes; the CSV from
//  this helper is the in-app evidence to read next to that trace. It never reports a power figure.

import Combine
import Foundation

/** One reading.
*/
nonisolated struct EnergySample: Codable, Equatable {
    var date: Date
    // `ProcessInfo.ThermalState` as text: nominal, fair, serious or critical.
    var thermalState: String
    var lowPowerMode: Bool
    // Total CPU seconds this process has used (user + system).
    var cpuSeconds: Double
    // Memory footprint in bytes.
    var memoryBytes: UInt64
}

/** Takes one reading. The system probe reads the process; a test passes its own.
*/
nonisolated protocol EnergyProbe: Sendable {
    /// Reads the process now.
    func sample(at date: Date) -> EnergySample
}

/** Reads the real process.
*/
nonisolated struct SystemEnergyProbe: EnergyProbe {
    /// Reads CPU time, memory, thermal state and Low Power Mode.
    func sample(at date: Date) -> EnergySample {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let cpu = Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1e6
            + Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1e6
        return EnergySample(
            date: date,
            thermalState: ThermalPolicy.name(of: ProcessInfo.processInfo.thermalState),
            lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
            cpuSeconds: cpu,
            memoryBytes: Self.footprint()
        )
    }

    // Resident memory from the kernel's task info; 0 if the call fails.
    private static func footprint() -> UInt64 {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? UInt64(info.resident_size) : 0
    }
}

/** Collects samples while a match is played and exports them.
    - Ceiling: 1 sample per second for a 30-minute match is 1,800 samples; 3,600 keeps a full hour, about 250 KB of
      CSV. Past that the oldest samples drop, so the log can never grow without bound.
*/
@MainActor
final class EnergyLog: ObservableObject {
    static let maxSamples = 3_600

    @Published private(set) var samples: [EnergySample] = []
    @Published private(set) var isRunning = false

    private let probe: any EnergyProbe
    private let interval: Duration
    private var task: Task<Void, Never>?

    init(probe: any EnergyProbe = SystemEnergyProbe(), interval: Duration = .seconds(1)) {
        self.probe = probe
        self.interval = interval
    }

    /// Takes one reading now.
    func record(at date: Date = Date()) {
        samples.append(probe.sample(at: date))
        if samples.count > Self.maxSamples {
            samples.removeFirst(samples.count - Self.maxSamples)
        }
    }

    /// Starts sampling every `interval` until `stop()`.
    func start() {
        guard !isRunning else { return }
        isRunning = true
        record()
        task = Task { [weak self, interval] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled else { break }
                self?.record()
            }
        }
    }

    /// Stops sampling.
    func stop() {
        task?.cancel()
        task = nil
        isRunning = false
    }

    /// Throws every sample away.
    func clear() {
        samples.removeAll()
    }

    /// The log as CSV with a header row.
    func csv() -> String {
        let formatter = ISO8601DateFormatter()
        var lines = ["time,thermal_state,low_power_mode,cpu_seconds,memory_bytes"]
        for sample in samples {
            lines.append("\(formatter.string(from: sample.date)),\(sample.thermalState),\(sample.lowPowerMode),"
                + "\(String(format: "%.3f", sample.cpuSeconds)),\(sample.memoryBytes)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Writes the CSV to a file and returns its URL, for the share sheet.
    func export(to directory: URL = FileManager.default.temporaryDirectory) throws -> URL {
        let url = directory.appendingPathComponent("astroship-energy-log.csv")
        try csv().write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}
