//  SoloSettingsTests.swift
//
//  SOFT-009: skillLevel 0...10, default 5, 1 the minimum shown to the player, and the setup shows the
//  strategy name and skill level. SOFT-025: the basic AIs are not gated.

import XCTest
@testable import Astroship_Apple_Apps

final class SoloSettingsTests: XCTestCase {

    func testDefaultIsFive() {
        XCTAssertEqual(SoloSettings().skillLevel, 5)
        XCTAssertEqual(SoloSettings.defaultSkillLevel, 5)
    }

    func testSkillLevelIsClampedToZeroThroughTen() {
        XCTAssertEqual(SoloSettings(skillLevel: -3).skillLevel, 0)
        XCTAssertEqual(SoloSettings(skillLevel: 99).skillLevel, 10)
        XCTAssertEqual(SoloSettings(skillLevel: 0).skillLevel, 0, "0 stays available for debugging")
    }

    func testPlayerNeverGetsLevelZero() {
        XCTAssertEqual(SoloSettings.forPlayer(skillLevel: 0).skillLevel, 1)
        XCTAssertEqual(SoloSettings.forPlayer(skillLevel: -5).skillLevel, 1)
        XCTAssertEqual(SoloSettings.forPlayer(skillLevel: 11).skillLevel, 10)
        XCTAssertEqual(SoloSettings.forPlayer(skillLevel: 7).skillLevel, 7)
    }

    func testSetupSummaryShowsStrategyNameAndLevel() {
        XCTAssertEqual(SoloSettings().setupSummary, "CrissCross, skill level 5 of 10")
        XCTAssertEqual(SoloSettings(skillLevel: 0).setupSummary, "DumbScan, skill level 0 of 10")
    }

    func testStrategyMappingIsDebugAtZeroAndCrissCrossOtherwise() {
        XCTAssertEqual(SoloSettings(skillLevel: 0).strategy, .dumbScan)
        for level in 1 ... 10 {
            XCTAssertEqual(SoloSettings(skillLevel: level).strategy, .crissCross)
        }
    }

    func testEveryStrategyBuildsAnAIWithItsName() {
        for strategy in AIStrategy.allCases {
            XCTAssertEqual(strategy.makeAI().name, strategy.displayName)
        }
    }

    func testSettingsRoundTripThroughCodable() throws {
        let settings = SoloSettings(skillLevel: 8)
        XCTAssertEqual(try JSONDecoder().decode(SoloSettings.self, from: JSONEncoder().encode(settings)), settings)
    }
}
