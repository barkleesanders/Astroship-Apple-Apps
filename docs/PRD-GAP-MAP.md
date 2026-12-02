# PRD Gap Map (Astroship-Product-Requirements-Document README rev F vs Astroship-Apple-Apps)

Generated 2026-12-01 on branch `nova/debug-code-ship-2026-12-01`. State is AFTER this branch's changes; where a row changed, the text says so. Citations are paths under `Astroship-Apple-Apps/`.

**Totals (66 requirement IDs): IMPLEMENTED 24, PARTIAL 17, MISSING 13, PRD-INCOMPLETE/AMBIGUOUS 12.**

Before this branch (measured from the baseline): the repo had no playable game, no test target, and a macOS build failure; SOFT-002, 007-012, 015, 020-022, 024, 025 and SYSA-002 were not met end to end.

| ID | Status | Evidence / what is missing |
|---|---|---|
| ELEC-001 | MISSING | Power budget needs Instruments Energy Log on a physical iPhone; not measurable on a simulator. No code change possible. |
| ELEC-002 | MISSING | 30-minute device measurement before the Dec 12 2026 TestFlight; needs hardware. UNMEASURED. |
| ELEC-003 | IMPLEMENTED | Solo play (SoloMatch.swift) makes no network call; the only radio use is GameKit sign-in at launch (MyApp.swift:11), which the requirement allows. |
| ELEC-004 | AMBIGUOUS | No public iPhone Duo fold/dual-display API exists (the architecture doc §7.8 asks the same). PRD does not say how to detect posture. Not invented. |
| ELEC-005 | PARTIAL | Starry background is dark (SoloBattleView.swift background). Lobby and setup screens use system light appearance (ContentView.swift, SoloSetupView.swift). |
| ELEC-006 | MISSING | Thermal behaviour needs a 30-min device run. UNMEASURED. |
| ELEC-007 | IMPLEMENTED | All play is by touch (BoardView.swift Button cells); nothing requires a Pencil. |
| ELEC-008 | IMPLEMENTED | No battery-dependent behaviour anywhere; macOS now builds (PlatformController.swift). |
| ELEC-009 | MISSING | v2028.0 backend; deliberately not built (architecture doc §8). |
| ELEC-010 | PARTIAL | A solo match survives backgrounding in memory (SoloMatch is a @StateObject) but is NOT persisted: a terminated app loses it. GameState is Codable (GameState.swift) so persistence is cheap, deferred (RNG state is private). |
| ELEC-011 | IMPLEMENTED | Nothing in the app depends on charger wattage. |
| MECH-001 | PARTIAL | iOS, iPadOS, visionOS-simulator and macOS 27 now build (was: macOS failed). No tvOS target, no Duo-specific two-display layout. |
| MECH-002 | MISSING | Apple Pencil support is a MAY (v2026.1+); not built. |
| MECH-003 | AMBIGUOUS | Merchandise (Decal Girl wrapper), not a repo requirement. Non-code. |
| SOFT-001 | IMPLEMENTED | Public repo, Unlicense (LICENSE). |
| SOFT-002 | IMPLEMENTED | SoloMatch.swift:17 plays a full solo game; SoloBattleView.swift is the screen. Was MISSING (no game loop). |
| SOFT-003 | PARTIAL | Transport (MatchMaking.swift) + versioned codec (MoveCodec.swift) exist; incoming moves are only logged (GameSession.swift:93). No online game loop, no turn sync. |
| SOFT-004 | MISSING | v2026.2 Apple Foundation Model AI; not in scope for v2026.0/1. |
| SOFT-005 | PARTIAL | 62 XCTest cases + MatchRecord history (MatchRecord.swift:13). 'Historical test data with added user comments' is not defined by the PRD. |
| SOFT-006 | PARTIAL | GameAI protocol exists (GameAI.swift:46) but its signature is nextShot(on:firingAt:using: inout SeededGenerator), not the PRD's nextShot(on:rng:). Intent met; the extra firingAt is needed because both sides are in one GameState. |
| SOFT-007 | IMPLEMENTED | CrissCrossAI (GameAI.swift:147): checkerboard hunt, adjacent-cell target, back to hunt after a sink. |
| SOFT-008 | IMPLEMENTED | DumbScanAI (GameAI.swift:124). |
| SOFT-009 | IMPLEMENTED | SoloSettings.swift:32 + SoloSetupView.swift: 0...10, default 5, player range 1...10, setup shows strategy and level. ASSUMED: level 0 = DumbScan, 1...10 = CrissCross (the PRD never says what a level changes). |
| SOFT-010 | IMPLEMENTED | SeededGenerator (GameAI.swift:27); AIRobustnessTests.testWholeMatchReplaysShotForShot. |
| SOFT-011 | IMPLEMENTED | SoloMatch fires AI shots through GameState.fire; invalid moves throw and change nothing (GameStateTests.testInvalidShotsChangeNothing). Fixed: ships of length 0/1/6+ and disconnected ships were accepted. |
| SOFT-012 | IMPLEMENTED | unknownCells treats .ship like fog (GameAI.swift); AIRobustnessTests.testShotsDoNotDependOnWhereUnhitShipsAreHidden (mutation-checked: a cheating AI fails it). The UI applies the same rule (CellState.asSeenOnEnemyGrid). |
| SOFT-013 | PARTIAL | 7 ships, lengths 2-5, exact cell count, in bounds, no overlap, connected (GameState.swift). Only the straight I footprint is generated (AIFleet, GameAI.swift:213); X / T / Y footprints are undefined (see AMBIGUOUS list). |
| SOFT-014 | AMBIGUOUS | The PRD numbering skips SOFT-014 (013 -> 015). Nothing to implement; maybe a deleted requirement. |
| SOFT-015 | IMPLEMENTED | SoloMatch.runAITurn (SoloMatch.swift:116) chooses the shot in Task.detached; SoloMatchTests: exactly one AI shot per player shot, none out of turn, 0 of N calls on the main thread. Required Core types to become nonisolated. |
| SOFT-016 | MISSING | v2026.2 LocalFoundationModelAI. |
| SOFT-017 | IMPLEMENTED | No server-side AI exists. |
| SOFT-018 | MISSING | v2027 AiCarey / AiBlaze trained on SQLite game saves. |
| SOFT-019 | AMBIGUOUS | 'Unlock friend invites on solo victories': no invite mechanism, no definition of 'unlock' (per win? per match count?). Not invented. |
| SOFT-020 | IMPLEMENTED | AIRobustnessTests, GameAITests, SoloMatchTests: determinism, shot legality, full games with a win and a loss. |
| SOFT-021 | IMPLEMENTED | MatchRecord (strategy, skillLevel, outcome, shotCount) written on every finished match (SoloMatch.finish). ASSUMED: JSON file in Application Support, not SwiftData (architecture doc names SwiftData); the value type moves to a @Model unchanged. |
| SOFT-022 | IMPLEMENTED | Every AI shot and result is text on screen (SoloBattleView lastEvent) and announced (SoloBattleView.swift:61); cells carry shape + VoiceOver label. |
| SOFT-023 | MISSING | 2D-only mode is a MAY; GRID_CONSTANTS.ONLY_2D is still an open TODO in Grid.swift. |
| SOFT-024 | IMPLEMENTED | AI never fires at .radar/.empty cells (unknownCells); no radar move exists. |
| SOFT-025 | IMPLEMENTED | Both AIs are available with no gate. |
| SOFT-026 | PARTIAL | Comment convention (/// public functions, /**/ types, // headers) is followed by new files; existing files mix styles. Cosmetic, not enforced. |
| INTE-001 | PARTIAL | Satisfied by 003 + 005 and parts of 004 / 006; see those rows. |
| INTE-002 | MISSING | v2027.X voice play. |
| INTE-003 | IMPLEMENTED | CellState symbols F · X O R + ship drawn as an outline (BoardView.swift CellView); AccessibilityTests. |
| INTE-004 | PARTIAL | Every cell has a Row/Column/Layer/state VoiceOver label (BoardView.swift:73) and tappable cells a hint; AccessibilityTests covers every CellState. Not every control has a hint, and labels are zero-based (see AMBIGUOUS). |
| INTE-005 | IMPLEMENTED | All game events shown as text (solo). |
| INTE-006 | PARTIAL | Reduce Motion (SoloBattleView.swift:15), increased contrast (BoardView.swift:31), system text styles for text. Cell glyphs are sized from the cell, not Dynamic Type. |
| INTE-007 | PARTIAL | Finger touch works; no Pencil-specific path (MECH-002 is a MAY). |
| INTE-008 | PARTIAL | Two panes side by side in landscape, stacked in portrait, measured cell size (BoardView.cellSize), grid over StarryBackground. No Duo posture detection (no API). |
| INTE-009 | MISSING | No VoiceCommand seam in SoloMatch / any view model. |
| INTE-010 | MISSING | v2027.X Siri voice play. |
| INTE-011 | PARTIAL | MyApp now starts Game Center (MyApp.swift:11) - it was bypassed by a TEMP view. Status + Try again shown (ContentView.swift:33). 'Debug builds use a sandbox tester account' is not enforced in code. |
| INTE-012 | PARTIAL | Find Opponent disabled until authenticated (MatchMaking.swift:205), status shown, disconnect handled. No online game follows the match. |
| SYSA-001 | PARTIAL | Test target + 62 tests now run (there was no target). Acceptance criteria / 'test reports' and the 'following TODO (3) requirements' are undefined in the PRD. |
| SYSA-002 | IMPLEMENTED | MARKETING_VERSION 2026.0; ProjectConfigTests. |
| SYSA-003 | IMPLEMENTED | Zero third-party libraries. |
| SYSA-004 | PARTIAL | Game Center sign-in only; no leaderboard or achievements. Author field is TODO. |
| SYSA-005 | MISSING | v2028.0 MAY; deliberately not built. |
| SYSA-006 | IMPLEMENTED | No ad SDK, no ad UI. |
| PROJ-001 | AMBIGUOUS | Process requirement (GitHub Issues + Linear); not code. |
| PROJ-002 | AMBIGUOUS | Hardware purchasing; not code. |
| PROJ-003 | AMBIGUOUS | Communication channels; not code. |
| PROJ-004 | AMBIGUOUS | Decision authority; not code. Used here: every product ambiguity is left to Blaze S. |
| PROJ-005 | AMBIGUOUS | Carey must review UX before public release; the new solo screens have NOT had that review. |
| REGU-001 | AMBIGUOUS | Business/distribution; not code. |
| REGU-002 | AMBIGUOUS | Evidence-of-compliance statement; not code. |
| CERT-001 | AMBIGUOUS | Literally 'TODO' in the PRD. |

## Ambiguities in the PRD (the ~40%) - listed, NOT decided
1. **Ship footprints (SOFT-013, Ship.swift diagram).** I / X / T / Y per length 2-5 are not defined; the ASCII diagram in `SHIP_CONSTANTS` is ambiguous. Only the straight I line is generated (ASSUMED, reversible). Manual placement UI is deferred for this reason: it would have to be rebuilt once shapes are fixed.
2. **What a skill level changes (SOFT-009).** ASSUMED 0 = DumbScan, 1-10 = CrissCross. Skill tuning was removed in an earlier commit (17a3a20).
3. **Friend-invite unlock (SOFT-019).** Mechanism and trigger undefined.
4. **VoiceOver coordinates (INTE-004).** Example "Row 3, Column 4" does not say 0- or 1-based. Code labels are zero-based plus a Layer. Not changed.
5. **Hidden-information protocol for online play (SOFT-003/INTE-012).** In Battleship the shot result must come from the owner of the grid. The PRD does not say whether placement is exchanged, committed, or trusted. This blocks the online game loop.
6. **Duo posture (ELEC-004, INTE-008).** No public fold API; "Duo" is treated as a large landscape iPhone (architecture doc §7.8).
7. **SOFT-014 missing from the numbering; SYSA-001 'TODO (3) requirements'; SYSA-004 / SOFT-002 author TODO; CERT-001 TODO.**
8. **Dates/pricing (README section 2).** Release price $4.69 vs Kickstarter $4 vs $8/year; blog posts say "no subscriptions" (Day24) while README plans $8/year in Jan 2028; the ad read says "$0 from the App Store". Day06 says 14x10 was found by playtesting hundreds of games (marketing copy, not a requirement). Ad read: TestFlight "ends in February" vs Kickstarter script "ends the same time as Kickstarter". Launch: App Store "April 2027" (ad read) vs "May 2027" (script) vs "Mar 5 2027" (architecture doc).
9. **Platform scope.** MECH-001 lists iPhone Duo, 4K Apple TV, macOS 27, iPhone 6.3"+; the Kickstarter script makes iPhone 17 and Apple TV a *stretch goal*; REGU-001 lists iOS, tvOS, visionOS. TARGETED_DEVICE_FAMILY "1,2,7" is iPhone, iPad, Vision (7), not Apple TV (3) as the architecture doc says.
10. **Kickstarter copy promises not in any requirement:** timer levels (Day10), themes every 3 levels (Day17), backer rocket skin and Pencil wrap (Day16/26), "servers 100% open source / Tailscale self-hosting" (script, Day01/11) while SYSA-005 says the backend "may" exist in v2028. These are marketing claims with no PRD requirement, no code.
