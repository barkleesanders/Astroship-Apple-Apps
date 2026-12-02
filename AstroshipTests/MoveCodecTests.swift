//  MoveCodecTests.swift
//
//  The wire format never trusts a peer: wrong version, out-of-bounds shots and malformed data are all
//  rejected (architecture doc Decision 1 and 2). Also the bounded debug log in GameSession.

import XCTest
@testable import Astroship_Apple_Apps

final class MoveCodecTests: XCTestCase {

    func testEveryMessageKindRoundTrips() throws {
        let messages: [AstroshipMessage] = [.ping, .surrender, .shot(x: 0, y: 0, z: 0), .shot(x: 13, y: 9, z: 3)]
        for message in messages {
            XCTAssertEqual(try MoveCodec.decode(MoveCodec.encode(message)), message)
        }
    }

    func testOutOfBoundsShotsAreRejectedOnEveryAxis() throws {
        for (x, y, z) in [(14, 0, 0), (-1, 0, 0), (0, 10, 0), (0, -1, 0), (0, 0, 4), (0, 0, -1), (Int.max, 0, 0)] {
            let data = try MoveCodec.encode(.shot(x: x, y: y, z: z))
            XCTAssertThrowsError(try MoveCodec.decode(data), "(\(x), \(y), \(z)) was accepted")
        }
    }

    func testFutureAndPastVersionsAreRejected() throws {
        for version in [0, MoveCodec.protocolVersion + 1, -1] {
            let data = try JSONEncoder().encode(AstroshipEnvelope(version: version, message: .ping))
            XCTAssertThrowsError(try MoveCodec.decode(data)) { error in
                guard case MoveCodec.MoveCodecError.unsupportedVersion(let seen) = error else {
                    return XCTFail("wrong error \(error)")
                }
                XCTAssertEqual(seen, version)
            }
        }
    }

    func testMalformedDataIsRejected() {
        for junk in ["", "{", "null", "[]", "{\"version\":1}", "{\"version\":1,\"message\":{\"nuke\":{}}}"] {
            XCTAssertThrowsError(try MoveCodec.decode(Data(junk.utf8)), "accepted: \(junk)")
        }
    }

    @MainActor
    func testGameSessionLogIsBoundedSoAPeerCannotGrowItWithoutLimit() {
        let session = GameSession.shared
        for index in 0 ..< (GameSession.maxLoggedMessages + 150) {
            session.log(.shot(x: index % 14, y: 0, z: 0), from: "peer")
        }
        XCTAssertEqual(session.receivedMessages.count, GameSession.maxLoggedMessages)
    }
}
