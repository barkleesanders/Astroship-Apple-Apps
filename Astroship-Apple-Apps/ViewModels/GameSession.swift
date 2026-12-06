//  GameSession.swift
//
//  Created by Blaze Sanders on 2026-11-06
//  For support email dev@astroship.store at Sol-X LLC
//
//  The one owner of the Game Center -> game wiring.
//
//  Before this file, GameCenterSDK and MatchMaking worked
//  on their own but nothing connected them:
//  - GameCenterSDK authenticated the local player, and
//  - MatchMaking could find an opponent and deliver Data,
//  but MatchMaking.shared.onDataReceived was never set,
//  so incoming moves were dropped, and MyApp never called
//  .gameCenterConnection(), so auth never started.
//
//  GameSession is the single place that:
//  1. sets onDataReceived exactly once (in init),
//  2. decodes + validates every incoming move with MoveCodec,
//  3. exposes sendShot/sendPing for the UI, and
//  4. keeps a small log so two devices can prove the link
//     works before any real game rules exist.
//
//  It is deliberately NOT the game itself. The rules live in GameState
//  and the online turn / commitment protocol lives in OnlineMatch; this
//  file only starts an OnlineMatch for the connected opponent and hands
//  it every validated AstroshipMessage (SOFT-003, INTE-012).

import Combine
import Foundation
import GameKit
import SwiftUI

/** One received move, for the lobby debug log.
*/
struct ReceivedMessage: Identifiable {
    let id = UUID()
    let playerName: String
    let message: AstroshipMessage
}

/** GameSession is the one owner of the Game Center to game wiring: it decodes every incoming move and hands it to the online match. */
@MainActor
final class GameSession: ObservableObject {
    static let shared = GameSession()

    // Ceiling on the debug log. A peer can send a message as fast as the network allows, so the log must not grow
    // without bound: 200 entries is far more than a match needs (a match is at most 560 shots).
    static let maxLoggedMessages = 200

    // Valid moves received from the opponent, newest last. Holds at most `maxLoggedMessages`.
    @Published private(set) var receivedMessages: [ReceivedMessage] = []
    // The last move this device sent, if any.
    @Published private(set) var lastSent: AstroshipMessage?
    // The last send/decode failure, if any. Shown in the lobby.
    @Published private(set) var lastError: String?
    // The online match in progress, if any (SOFT-003). Set by `startOnlineMatch()`.
    @Published private(set) var online: OnlineMatch?

    private init() {
        // MatchMaking calls this on the main thread, but the
        // explicit @MainActor hop keeps this correct even if
        // that ever changes, and in Swift 6 mode.
        MatchMaking.shared.onDataReceived = { [weak self] data, player in
            Task { @MainActor in
                self?.handleIncoming(data, from: player)
            }
        }
    }

    /// Send a shot at a cell. Validates the cell locally
    /// before anything goes on the wire.
    func sendShot(x: Int, y: Int, z: Int) {
        send(.shot(x: x, y: y, z: z))
    }

    /// Send a connectivity check. No game effect.
    func sendPing() {
        send(.ping)
    }

    /// Tells the opponent this player concedes the match.
    func sendSurrender() {
        send(.surrender)
    }

    /// Starts an online match against the connected Game Center opponent. Does nothing without one.
    func startOnlineMatch() {
        guard let opponent = MatchMaking.shared.match?.players.first, MatchMaking.shared.isReady else {
            lastError = "Find an opponent first."
            return
        }
        guard let ids = OnlineIdentity.pair(local: GameCenterSDK.shared.playerID, opponent: opponent.gamePlayerID) else {
            lastError = "Game Center did not say who is playing. Sign in again, then find an opponent."
            return
        }
        lastError = nil
        online = OnlineMatch(localPlayerID: ids.local, opponentPlayerID: ids.opponent) { message in
            try MatchMaking.shared.send(try MoveCodec.encode(message))
        }
    }

    /// Forgets the finished or abandoned online match.
    func endOnlineMatch() {
        online = nil
    }

    private func send(_ message: AstroshipMessage) {
        lastError = nil
        do {
            let data = try MoveCodec.encode(message)
            try MatchMaking.shared.send(data)
            lastSent = message
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Appends to the debug log, dropping the oldest entries past `maxLoggedMessages`.
    func log(_ message: AstroshipMessage, from playerName: String) {
        receivedMessages.append(ReceivedMessage(playerName: playerName, message: message))
        if receivedMessages.count > Self.maxLoggedMessages {
            receivedMessages.removeFirst(receivedMessages.count - Self.maxLoggedMessages)
        }
    }

    private func handleIncoming(_ data: Data, from player: GKPlayer) {
        do {
            // Throws on a bad version or an out-of-bounds shot.
            // Invalid moves are logged as errors and never applied.
            let message = try MoveCodec.decode(data)
            log(message, from: player.displayName)
            online?.receive(message)
        } catch {
            lastError = error.localizedDescription
        }
    }
}
