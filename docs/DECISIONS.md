# Decisions (round 2, 2026-12-01)

Barklee authorized completing every ambiguous or undefined item of the PRD by making a conservative, standards-idiomatic,
reversible decision and recording it here. Each entry: decision, alternatives considered, why, how to reverse it.
The same decisions are written into the PRD fork (`Astroship-Product-Requirements-Document`, branch
`nova/complete-prd-2026-12-01`, `DECISIONS-ROUND2.md` and the README requirement text).

## D-01 Ship footprints (SOFT-013)
**Decision.** Footprints are flat canonical shapes, rotated and reflected anywhere on the 14x10x4 board (all 48 signed axis
permutations, de-duplicated, flat orientations first).
- length 2: **I** (2 in a line); length 3: **I**; length 4: **I** or **T** (3 in a bar plus 1 under the middle);
  length 5: **I**, **X** (plus sign), **T** (3-bar with a 2-cell stem), **Y** (4 in a line with a bump on the 2nd cell).
- The fleet is seven ships of lengths 2, 2, 3, 3, 4, 4, 5. Orientation counts (tested): 2D I=2, T=4, X=1, Y=8; 3D I=3, T=12, X=3, Y=24.
- Manual placement (`PlacementView` / `PlacementModel`): pick a shape, rotate, aim with finger, Pencil or pointer, lift to place.
**Alternatives.** Adding bent shapes (L / V) so length 3 is not always straight: rejected, the PRD names only I, X, T, Y. Reading the
ASCII diagram in `Ship.swift` literally: rejected, it is ambiguous (the PRD fork documents the same shapes).
**Why.** Smallest set that gives every name in the requirement a legal use and keeps all ships connected.
**Reverse.** Edit `ShipShape.shapes(forLength:)` / `canonicalCells(length:)` in `Core/ShipFootprint.swift`; tests state the expected counts.

## D-02 Online hidden-information protocol (SOFT-003, INTE-012)
**Decision.** Wire protocol version 2 (version 1 messages still decode). Before the first shot each side sends
`commit(SHA-256(canonical fleet + "#" + nonce))` (64 lowercase hex characters; the nonce is 16 random bytes). The side with the
smaller Game Center player id fires first, computed identically on both devices. A shot is `shot(x,y,z)`; **only the owner of the grid
answers**, with `shotResult(x,y,z,miss|hit|sunk,defeated)`. When a fleet is sunk the loser sends `reveal(ships, nonce)`; the winner checks
(1) the hash matches the commitment, (2) the fleet is legal (seven ships, lengths, footprints, in bounds, no overlap), (3) replaying every
shot against it gives exactly the answers that were claimed, then sends its own `reveal` for the loser to check. Out-of-turn shots, second
commitments, unsolicited answers, impossible "defeated" claims and failed reveals end the match as `cheatingDetected`. Surrender and disconnect end it with nothing to verify.
**Alternatives.** Trusting the peer (rejected: violates "never trust a peer"); a server referee (rejected: SOFT-017, no server in v2026.x);
a coin-flip message for first turn (rejected: needs another round trip and another thing to cheat).
**Why.** A hash commitment is the standard fix for Battleship's hidden information with no trusted third party.
**Reverse.** Bump `MoveCodec.protocolVersion`; the state machine is `OnlineMatch` (see `STATE-MACHINES.md`). Residual limit: a player
who never reveals (rage quits) is `disconnected`, not proven honest. A player can grind nonces to bias a commitment but cannot change a placed ship.

## D-03 Skill levels (SOFT-009)
**Decision.** Keep the round-1 mapping (0 = DumbScan, 1-10 = CrissCross) and tune CrissCross: level 10 never errs; each level below adds
4% to the chance that a shot ignores both modes and goes to a random unknown cell (level 1 = 36%, level 5 = 20%). Dice are rolled only when the chance is above zero, so level 10 plays exactly as before (tested). Level 1 needs measurably more shots than level 10 (tested over 30 seeded games).
**Alternatives.** Limiting target mode or checkerboard hunting by level: rejected, more invasive. **Reverse.** `CrissCrossAI.errorRate`.

## D-04 VoiceOver and spoken coordinates (INTE-004, INTE-010)
**Decision.** Rows, columns and layers are announced and spoken **from 1** ("Row 3, Column 4, Layer 1"); the board, the wire format and
the save files stay 0-based. The conversion is in `CellState.spoken(_:)` and `VoiceCommand.point`.
**Alternatives.** 0-based speech: rejected, people count from 1. **Reverse.** Change `CellState.spoken` (one place; tests name the values).

## D-05 Friend-invite unlock (SOFT-019)
**Decision.** Friend invites unlock after the **first solo victory**, stay unlocked for good (a later loss does not relock), and are
persisted in `progress.json`. The "Invite a Friend" button is disabled with the explanation until then, then opens the Game Center
matchmaking UI (`GKMatchmakerViewController`), which contains the standard "Invite Friends" flow. That UI is the invite seam.
**Alternatives.** Unlock per win or after N wins: rejected, "unlock" reads as a one-time event. A custom invite sheet: rejected, GameKit already ships one. **Reverse.** `PlayerProgress.recordSoloResult`.

## D-06 iPhone Duo posture (ELEC-004, INTE-008)
**Decision.** No fold or dual-display API exists, so the layout is **adaptive**: two panes side by side when the space is wider than tall
(or a regular-width window nearly square), stacked otherwise, with the cell size measured from the real space (`BoardGeometry.arrangement`).
A Duo is whatever window the system gives. **Alternatives.** Private or hinge-sensing APIs: rejected, not public. **Reverse.** `BoardGeometry.arrangement`.

## D-07 Vacant and undefined requirement text (SOFT-014, CERT-001, SYSA-001)
**Decision.** SOFT-014 is **intentionally vacant** (the numbering skips it; nothing to implement). CERT-001 is **intentionally vacant**: the PRD says
"TODO", and no certification scheme applies to a free open-source game in v2026.x; the compliance evidence is the test report. SYSA-001's
"TODO (3) requirements" resolve to the three IDs it lists (INTE-001, INTE-002, SOFT-005): `docs/ACCEPTANCE-CRITERIA.md` gives their strict criteria and
`scripts/test-report.sh` produces `docs/TEST-REPORT.md`. These statements are in the PRD fork too, so the documentation is the completion for these IDs.

## D-08 GameAI signature (SOFT-006)
**Decision.** The protocol keeps `nextShot(on:firingAt:using:)` because one `GameState` holds both sides and the AI must be told which side it shoots at. A protocol-extension **adapter** `nextShot(on:rng:)` matches the PRD's shape and fires at the human (`.me`), which is what the computer opponent always does. An async `chooseShot` (default = `nextShot`) lets the on-device model wait for its answer.
**Reverse.** Remove the adapter. Tested: the adapter equals the general form.

## D-09 History storage (SOFT-005, SOFT-018, SOFT-021)
**Decision.** JSON in Application Support (`match-history.json`, capped at 500 records, comments capped at 500 characters), not SQLite (PRD SOFT-018) or SwiftData (architecture doc). Records gained `playerShipCells` and `comment` (optional, so old files still load, tested). The personalities read the same records, so "trained on game saves" holds. **Alternatives.** SQLite/SwiftData: rejected for v2026.x, no third-party DB (SYSA-003) and a @Model adds nothing while the value type is the same. **Reverse.** Move `MatchRecord` into a @Model.

## D-10 Backend (ELEC-009, SYSA-005)
**Decision.** Client protocol + `DisabledBackendClient`, a factory that returns it unless `FeatureFlags.backendEnabled` AND a URL are set, and an open-source FastAPI stub (`server/`, health endpoint, 2 tests, not deployed). The flag is `false`. Nothing touches the network (ELEC-003).

## D-11 Comment convention (SOFT-026)
**Decision.** "Public function" = any function not marked `private` / `fileprivate`. Rules: file starts with a `//` header; every non-private function has a `///` comment directly above; every top-level type has a `/** */` comment directly above; `///` and `/** */` appear nowhere else (properties, enum cases, bodies and private functions use `//`). Enforced by `CommentConventionTests`, which reads the real sources.

## D-12 tvOS (MECH-001)
**Decision.** tvOS is a platform of the existing multiplatform app target (`SUPPORTED_PLATFORMS` gained `appletvos appletvsimulator`, device family 3). It shares the whole core and the lobby; tvOS-only gaps are handled with `#if os(tvOS)` (no Slider: a Picker; no Foundation Models: the opponent falls back to CrissCross). **Reverse.** Remove the two platform names.

## D-13 Apple Pencil (MECH-002, INTE-007)
**Decision.** One input path for finger, Pencil and pointer: aiming highlights the cell under the tip, and the cell under the tip when it lifts is played (`BoardView`, `BoardGeometry.cell(at:)`). Pressure and tilt are ignored (pressure-agnostic). Cells also expose a VoiceOver activate action. Hover (Pencil hover, pointer) previews the aimed cell. **Not done:** Pencil double-tap/squeeze gestures (no requirement).

## D-14 On-device model (SOFT-004, SOFT-016)
**Decision.** `LocalFoundationModelAI` asks the system model for one cell as text, behind `canImport(FoundationModels)` and not tvOS, only when `SystemLanguageModel.default.availability == .available`. Its answer is accepted only if it is an unknown playable cell; otherwise (unavailable, unparsable, illegal, thrown error) CrissCross plays. The model sees only public information. SDK evidence: `FoundationModels.framework` is in the iOS, macOS and visionOS SDKs of Xcode 27.2, and "unavailable in tvOS" there. On the iOS simulator the model is not supported, so the tests exercise the fallback and a scripted fake; the real model call is UNMEASURED (needs a device with Apple Intelligence).

## D-15 Energy and thermal (ELEC-001/002/006)
**Decision.** `EnergyLog` samples thermal state, Low Power Mode, CPU seconds and memory each second and exports CSV; it never states watts. `ThermalMonitor` drops animation at serious and the background image at critical. Device behaviour and wattage are **UNMEASURED**.

## D-16 Game Center reporting (SYSA-004)
**Decision.** Two leaderboards and three achievements, defined in code and reported after each solo victory. Dashboard registration is an external step (`docs/GAME-CENTER-SETUP.md`).

## D-17 Persistence and restore (ELEC-010)
**Decision.** The solo match (rules state, settings, the AI's random state, shot count) is saved after every change and on leaving the foreground, deleted when the match ends, and reopened on launch. An unreadable or newer-version save is deleted, never crashed on.

## D-18 Marketing claims and dates (PRD only)
**Decision.** Kickstarter promises move to `MARKETING-CLAIMS.md` as explicit non-requirements; conflicting dates/prices resolve to the README's own latest values; see the PRD fork's `DECISIONS-ROUND2.md`.
