//  Backend.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  The client side of the v2028.0 backend (SYSA-005, ELEC-009): cross-platform play, analytics and anti-cheat on
//  an open-source FastAPI server (the stub lives in server/). It is OFF by default (DECISIONS D-10): the feature
//  flag is false, the factory hands out a client that refuses every call, and no URL is baked in. Until a server
//  exists and the flag is turned on, nothing here touches the network (ELEC-003, SOFT-017).

import Foundation

/// The switch. Flip it, and give a server URL, to enable the backend in a future release.
nonisolated enum FeatureFlags {
    static let backendEnabled = false
}

/// Where the backend is, if anywhere.
nonisolated struct BackendConfiguration: Equatable {
    var enabled = FeatureFlags.backendEnabled
    var baseURL: URL?
}

/// What the server's /health endpoint says.
nonisolated struct BackendHealth: Codable, Equatable {
    var status: String
    var version: String
}

nonisolated enum BackendError: Error, LocalizedError, Equatable {
    case disabled
    case badStatus(Int)

    var errorDescription: String? {
        switch self {
        case .disabled: "The backend is turned off."
        case let .badStatus(code): "The backend answered with status \(code)."
        }
    }
}

/// Everything the app will ask of the backend. v2028.0 adds calls here; today only the health check exists.
nonisolated protocol BackendClient: Sendable {
    func health() async throws -> BackendHealth
}

/// The client used while the backend is off. Every call fails with `.disabled` and sends nothing.
nonisolated struct DisabledBackendClient: BackendClient {
    func health() async throws -> BackendHealth { throw BackendError.disabled }
}

/// Fetches data for the HTTP client; `URLSession` in the app, a stub in a test.
nonisolated protocol BackendTransport: Sendable {
    func data(from url: URL) async throws -> (Data, Int)
}

nonisolated struct URLSessionTransport: BackendTransport {
    func data(from url: URL) async throws -> (Data, Int) {
        let (data, response) = try await URLSession.shared.data(from: url)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}

/// Talks to a real server. Only ever built by `BackendClientFactory`, and only when the backend is enabled.
nonisolated struct HTTPBackendClient: BackendClient {
    let baseURL: URL
    let transport: any BackendTransport

    func health() async throws -> BackendHealth {
        let (data, status) = try await transport.data(from: baseURL.appendingPathComponent("health"))
        guard status == 200 else { throw BackendError.badStatus(status) }
        return try JSONDecoder().decode(BackendHealth.self, from: data)
    }
}

nonisolated enum BackendClientFactory {
    /// A real client only when the backend is enabled AND a URL is given; otherwise the disabled client.
    static func make(_ configuration: BackendConfiguration,
                     transport: any BackendTransport = URLSessionTransport()) -> any BackendClient {
        guard configuration.enabled, let url = configuration.baseURL else { return DisabledBackendClient() }
        return HTTPBackendClient(baseURL: url, transport: transport)
    }
}
