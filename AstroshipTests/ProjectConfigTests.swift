//  ProjectConfigTests.swift
//
//  SYSA-002: calendar version numbers (v2026.1, v2027.42) in every release.

import XCTest
@testable import Astroship_Apple_Apps

final class ProjectConfigTests: XCTestCase {

    func testAppVersionIsACalendarVersion() throws {
        let version = try XCTUnwrap(Bundle(for: SoloMatch.self).infoDictionary?["CFBundleShortVersionString"] as? String)
        XCTAssertNotNil(version.range(of: #"^20\d\d\.\d+$"#, options: .regularExpression),
                        "version \(version) is not YYYY.N (SYSA-002)")
    }
}
