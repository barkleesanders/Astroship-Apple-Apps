# PRD Gap Map, round 2 (Astroship-Product-Requirements-Document README rev F vs Astroship-Apple-Apps)

Regenerated 2026-12-01 on branch `nova/complete-all-2026-12-01`. Round 1 ended with 24 IMPLEMENTED, 17 PARTIAL, 13 MISSING, 12 AMBIGUOUS.
Every ambiguity was decided in `DECISIONS.md` (D-01 to D-18).

**Totals (66 requirement IDs): IMPLEMENTED 53, IMPLEMENTED (code) / UNMEASURED (device measurement) 3, DOCUMENTED (non-code) 10. PARTIAL 0, MISSING 0, AMBIGUOUS 0.**

Statuses: **IMPLEMENTED** = code, tests and (where relevant) a simulator run. **IMPLEMENTED (code) / UNMEASURED** = all code written and
tested; the physical-device number is not claimed. **DOCUMENTED (non-code)** = the requirement is a process, business or vacancy
statement completed by documentation in the PRD fork. Rows that mention "UNMEASURED" inside an IMPLEMENTED row name one thing that only a device
or a live service can prove; the code for it is complete.

External blockers that remain (none is code): physical-device measurement (ELEC-001/002/006, real Siri, real two-device Game Center, the
real Foundation Model), and App Store / TestFlight (placeholder bundle ID, no App Store Connect record or signing identity).

| ID | Status | Evidence |
|---|---|---|
| ELEC-001 | IMPLEMENTED (code) / UNMEASURED (device measurement) | `Services/EnergyLog.swift` samples thermal state, Low Power Mode, CPU and memory and exports CSV (EnergyLogTests). The 5 W / 7 W figures need Xcode Instruments Energy Log on a physical iPhone: UNMEASURED. |
| ELEC-002 | IMPLEMENTED (code) / UNMEASURED (device measurement) | Same helper; the 30-minute device run before the Dec 12 2026 TestFlight is UNMEASURED (no device in this lane). |
| ELEC-003 | IMPLEMENTED | Solo play makes no network call (`SoloMatch.swift`); the backend is off (`Backend.swift`, BackendTests); the radio is used only by Game Center sign-in and online play. |
| ELEC-004 | IMPLEMENTED | D-06: adaptive layout keyed to window geometry and size class (`BoardGeometry.arrangement`, BoardGeometryTests); no fold API exists. |
| ELEC-005 | IMPLEMENTED | `StarryScreen.swift` gives every screen the dark scheme and starry background; `MyApp.swift` forces dark (AccessibilityCatalogTests scans every screen). |
| ELEC-006 | IMPLEMENTED (code) / UNMEASURED (device measurement) | `Services/ThermalMonitor.swift` drops animation at serious and the background image at critical (ThermalPolicyTests, ThermalMonitorTests with injected state). Whether a 30-minute match stays cool is UNMEASURED. |
| ELEC-007 | IMPLEMENTED | All play works by touch; nothing needs a Pencil. |
| ELEC-008 | IMPLEMENTED | No battery-dependent behaviour; macOS and tvOS build. |
| ELEC-009 | IMPLEMENTED | `Services/Backend.swift` + `server/` FastAPI stub (D-10), OFF by default; BackendTests and server pytest. |
| ELEC-010 | IMPLEMENTED | `SoloMatchSnapshot` saved after every change and on leaving the foreground, reopened on launch (D-17); PersistenceTests resume a match shot for shot; verified on the simulator by terminating and relaunching. |
| ELEC-011 | IMPLEMENTED | Nothing depends on charger wattage. |
| MECH-001 | IMPLEMENTED | iOS, iPadOS, macOS 27, visionOS and tvOS (D-12) all build in Debug and Release; shared core; tvOS lobby is the shared lobby with `#if os(tvOS)` gaps. |
| MECH-002 | IMPLEMENTED | D-13: one input path for finger, Pencil and pointer in `BoardView` (aim, lift to play; hover preview); `BoardGeometry.cell(at:)` tested including NaN/infinite points. |
| MECH-003 | DOCUMENTED (non-code) | Merchandise is not a repo requirement: PRD fork `docs/process/MECH-003.md`. |
| SOFT-001 | IMPLEMENTED | Public repo, Unlicense. |
| SOFT-002 | IMPLEMENTED | `SoloMatch.swift` plays a full solo game (SoloMatchTests, AIRobustnessTests). |
| SOFT-003 | IMPLEMENTED | `OnlineMatch.swift` + `PlacementCommitment.swift` + `MoveCodec` v2 + `GameSession`/`OnlineBattleView` (D-02). OnlineMatchTests play whole matches between two instances and catch seven kinds of cheating (mutation-checked). Real two-device Game Center play is UNMEASURED (needs two signed-in devices). |
| SOFT-004 | IMPLEMENTED | `LocalFoundationModelAI` (D-14): model behind availability checks with a tested CrissCross fallback; the real model call is UNMEASURED on this simulator. |
| SOFT-005 | IMPLEMENTED | `MatchRecord` history with user comments (`MatchHistoryView`), deterministic `HistoricalTestData`, old files still load (PersistenceTests); test reports under SYSA-001. |
| SOFT-006 | IMPLEMENTED | D-08: `nextShot(on:rng:)` adapter on every GameAI, equal to the general form (RulesExtensionTests). |
| SOFT-007 | IMPLEMENTED | `CrissCrossAI` (GameAITests, OpponentTests). |
| SOFT-008 | IMPLEMENTED | `DumbScanAI`. |
| SOFT-009 | IMPLEMENTED | `SoloSettings` + `SoloSetupView`: levels 0-10, default 5, strategy and level shown; D-03 tunes CrissCross by level. |
| SOFT-010 | IMPLEMENTED | `SeededGenerator` (now Codable); whole matches replay shot for shot, also across save and resume. |
| SOFT-011 | IMPLEMENTED | Invalid moves throw and change nothing (GameStateTests, OnlineMatchTests). |
| SOFT-012 | IMPLEMENTED | No AI reads hidden ships, including AiCarey, AiBlaze and the model prompt (OpponentTests). |
| SOFT-013 | IMPLEMENTED | D-01: I / X / T / Y footprints, AI fleets and manual placement (`PlacementView`, `PlacementModel`); FootprintTests. |
| SOFT-014 | DOCUMENTED (non-code) | D-07: intentionally vacant (numbering skips it); stated in the PRD fork. |
| SOFT-015 | IMPLEMENTED | AI shot chosen off the main thread (SoloMatchTests). |
| SOFT-016 | IMPLEMENTED | `LocalFoundationModelAI: GameAI`, drop-in for CrissCross (OpponentTests). |
| SOFT-017 | IMPLEMENTED | No server-side AI. |
| SOFT-018 | IMPLEMENTED | `AiCareyAI`, `AiBlazeAI` weighted by `HistoryHeatmap` from the match history; selectable in solo setup (D-09). The history is JSON, not SQLite. |
| SOFT-019 | IMPLEMENTED | D-05: unlock on the first solo victory, persisted (`PlayerProgress`), invite via the Game Center matchmaking UI; PersistenceTests. |
| SOFT-020 | IMPLEMENTED | AI determinism, legality and full games. |
| SOFT-021 | IMPLEMENTED | MatchRecord per finished match, now with the player fleet. |
| SOFT-022 | IMPLEMENTED | Every event is text on screen and announced. |
| SOFT-023 | IMPLEMENTED | `GameState.playableDepth` / `GRID_CONSTANTS.ONLY_2D_DEPTH`; "2D only" toggle in solo setup; AI, fleets, shots and persistence honour it (RulesExtensionTests, FootprintTests). |
| SOFT-024 | IMPLEMENTED | No radar move exists; AI never fires at resolved cells. |
| SOFT-025 | IMPLEMENTED | All opponents are free. |
| SOFT-026 | IMPLEMENTED | D-11: whole source tree swept; `CommentConventionTests` enforce it on the real sources. |
| INTE-001 | IMPLEMENTED | Satisfied by INTE-003 to 006 (see ACCEPTANCE-CRITERIA.md). |
| INTE-002 | IMPLEMENTED | Voice seam + Siri intents (`AstroshipIntents.swift`): start a solo match, fire at a cell, start the battle, status. VoiceMatchTests. Real Siri invocation on a device is UNMEASURED. |
| INTE-003 | IMPLEMENTED | Shape + text label (AccessibilityTests). |
| INTE-004 | IMPLEMENTED | Cell labels count from 1 (D-04); every control has a label and hint from `A11yControl` (AccessibilityCatalogTests scan every Button, Picker, Toggle, Slider, TextField, NavigationLink). |
| INTE-005 | IMPLEMENTED | All game events are text. |
| INTE-006 | IMPLEMENTED | Dynamic Type for cell glyphs (`ScaledMetric` + `BoardGeometry.glyphFontSize`), Reduce Motion, increased contrast. |
| INTE-007 | IMPLEMENTED | = MECH-002. |
| INTE-008 | IMPLEMENTED | D-06 adaptive layout; both panes always fit (BoardGeometryTests). |
| INTE-009 | IMPLEMENTED | `VoiceCommand`, `VoiceCommandReceiver`, `VoiceCommandDriver`, `VoiceCommandParser`; `SoloMatch` conforms; tested with a fake driver. |
| INTE-010 | IMPLEMENTED | Siri through AppIntents on top of the seam (see INTE-002). |
| INTE-011 | IMPLEMENTED | `BuildEnvironment`: the sandbox tester note exists only in Debug builds (BuildEnvironmentTests); lobby shows status + Try again. |
| INTE-012 | IMPLEMENTED | Find Opponent gated on sign-in, "Start online match" plays the whole match, disconnect handled (`MatchMaking.leaveMatch` ends the online match). |
| SYSA-001 | IMPLEMENTED | D-07: `docs/ACCEPTANCE-CRITERIA.md` + `scripts/test-report.sh` -> `docs/TEST-REPORT.md` (committed). |
| SYSA-002 | IMPLEMENTED | MARKETING_VERSION 2026.0 (ProjectConfigTests). |
| SYSA-003 | IMPLEMENTED | Zero third-party libraries (CryptoKit, GameKit, AppIntents, FoundationModels are Apple frameworks). |
| SYSA-004 | IMPLEMENTED | `GameCenterReporting.swift`: 2 leaderboards + 3 achievements submitted through GameKit after each victory (GameCenterReportingTests). Registering the IDs in App Store Connect is an external step (`docs/GAME-CENTER-SETUP.md`); live submission is UNMEASURED. |
| SYSA-005 | IMPLEMENTED | See ELEC-009. |
| SYSA-006 | IMPLEMENTED | No ads. |
| PROJ-001 | DOCUMENTED (non-code) | PRD fork `docs/process/PROJ-001.md`: issues live in the fork repo. |
| PROJ-002 | DOCUMENTED (non-code) | PRD fork `docs/process/PROJ-002.md`: hardware purchasing is the owner's. |
| PROJ-003 | DOCUMENTED (non-code) | PRD fork `docs/process/PROJ-003.md`: communication channels. |
| PROJ-004 | DOCUMENTED (non-code) | PRD fork `docs/process/PROJ-004.md`: decision authority is Barklee for this fork. |
| PROJ-005 | DOCUMENTED (non-code) | PRD fork `docs/process/PROJ-005.md`: UX review checklist. |
| REGU-001 | DOCUMENTED (non-code) | PRD fork `docs/process/REGU-001.md`: distribution notes. |
| REGU-002 | DOCUMENTED (non-code) | PRD fork `docs/process/REGU-002.md`: compliance statement. |
| CERT-001 | DOCUMENTED (non-code) | PRD fork `docs/process/CERT-001.md`: D-07: intentionally vacant, reason stated. |
