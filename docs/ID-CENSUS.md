# Canonical-ID census (2026-12-01)

| Identity | Source of truth | Where else it appears | Verdict |
|---|---|---|---|
| Player (online) | `GKLocalPlayer.gamePlayerID` (GameCenterSDK.swift `playerID`) | `GKPlayer.displayName` is used ONLY for display (`GameSession.log(_:from:)` playerName, `MatchMaking.opponentName`) | OK. File header says never use the name as an ID; nothing keys on it. |
| Cell / coordinate | `GridPoint(x, y, z)`; storage `grid[z][y][x]` (z outermost) | `MoveCodec` `.shot(x:y:z:)`, `CellState.label(at:)` ("Row y, Column x, Layer z"), AI `GridPoint` | Consistent everywhere; bounds come from `GRID_CONSTANTS` only (14x10x4). Boundary tests: `testOutOfBoundsShotsAreRejectedOnEveryAxis`. `GridPoint(-1,-1,-1)` is now the AI "no shot" sentinel and is rejected as out of bounds. |
| Ship | none - `ShipAsset` has no id; `PlacedShip` is identified by its `cells`; `ShotResult.sunk(PlacedShip)` returns a copy | `ShipAsset.gridLocation` `[x,y,z]` is the origin cell, set by `GameState` (first cell) | Acceptable while ships are unique by position; add an id when the X/T/Y footprints and skins land. |
| Side | `enum Side { me, opponent }` | `GamePhase.over(winner:)`, `currentTurn` | OK. "opponent" means the computer in solo and the remote player online; `GameState.opponentGrid` is the AI's fleet in solo. |
| Match record | `MatchRecord.id` (UUID, generated at creation) | persisted in JSON | OK; no external ID. |
| Log entry | `ReceivedMessage.id = UUID()` per instance | SwiftUI List identity only | OK. |
| Wire protocol | `MoveCodec.protocolVersion = 1` | `AstroshipEnvelope.version` | OK; bump rule documented in the file. |
| Product ID | PRODUCT_BUNDLE_IDENTIFIER `devplaceholder.$(PROJECT_UNIQUE_VALUE).Astroship-Apple-Apps` | entitlements Game Center | **Placeholder.** Game Center and StoreKit cannot work until a real bundle ID and App Store Connect record exist (owner decision, not attempted). |
| Grid dimensions | `GRID_CONSTANTS` | README/architecture doc say 14x10; PRD says 14x10x4 for the board | Single source in code. |
