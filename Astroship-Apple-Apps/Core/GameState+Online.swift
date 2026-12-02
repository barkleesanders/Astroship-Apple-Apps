//  GameState+Online.swift
//
//  Created for Astroship (Sol-X LLC) on 2026-12-01
//  For support email dev@astroship.store
//
//  Pure Swift. The two operations an online match needs that a solo match does not. In solo play one GameState
//  knows both fleets. Online, each device knows only its own fleet; the other fleet is known only through the
//  answers the other device gives (DECISIONS D-02).

import Foundation

extension GameState {

    /// Starts an online battle: my fleet is placed, the opponent's is hidden on the other device.
    /// - Parameter firstTurn: who fires first, decided by both devices with the same rule.
    mutating func beginOnlineBattle(firstTurn: Side) throws {
        guard phase == .placement else { throw GameStateError.notInPlacement }
        guard !myShips.isEmpty else { throw GameStateError.noShipsPlaced }
        phase = .battle
        currentTurn = firstTurn
    }

    /// Records the answer to a shot I fired. Throws without changing anything when it is not my turn, the cell is
    /// off the board or was already shot. The turn passes to the opponent unless I have won.
    /// - Parameter defeated: the opponent said that was its last ship. The caller decides whether to believe it.
    mutating func recordMyShot(at point: GridPoint, outcome: ShotOutcome, defeated: Bool) throws {
        guard phase == .battle else { throw GameStateError.notInBattle }
        guard currentTurn == .me else { throw GameStateError.notYourTurn }
        guard point.isPlayable(depth: playableDepth) else { throw GameStateError.outOfBounds(point) }
        guard opponentGrid[point.z][point.y][point.x] == .fog else { throw GameStateError.alreadyFired(point) }
        opponentGrid[point.z][point.y][point.x] = outcome == .miss ? .miss : .hit
        if defeated {
            phase = .over(winner: .me)
        } else {
            currentTurn = .opponent
        }
    }
}
