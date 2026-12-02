# Acceptance criteria (SYSA-001)

SYSA-001 asks for test reports that demonstrate requirement **validation** (the right thing was built), with strict
acceptance criteria for INTE-001, INTE-002 and SOFT-005, and verification for the rest. `scripts/test-report.sh` runs
the full suite and writes `docs/TEST-REPORT.md` from this table: every row lists the test classes that prove it, and the
report marks a row PASS only when every listed class ran and every test in it passed. A class that did not run is
reported as NOT RUN, never as a pass.

Format: `| ID | criterion | test classes |`. Keep it one row per ID, one line per row (the script parses it).

## The three IDs SYSA-001 names (strict criteria)

| ID | criterion | test classes |
|---|---|---|
| INTE-001 | A colorblind or deaf player can play the full game: no state is told apart by colour alone (INTE-003), every cell and control is announced by VoiceOver (INTE-004), every event is text on screen (INTE-005), and Dynamic Type, Reduce Motion and increased contrast are honoured (INTE-006). | AccessibilityTests, AccessibilityCatalogTests, BoardGeometryTests, SoloMatchTests |
| INTE-002 | The v2026.x releases carry the VoiceCommand seam (INTE-009) and a working Siri path: a spoken phrase becomes a VoiceCommand, the command runs on the match, and the answer is a full sentence. Rows, columns and layers are spoken from 1. Refusals are spoken, not silent. | VoiceParserTests, VoiceMatchTests |
| SOFT-005 | Historical test data is preserved with user comments: every finished match is recorded, a comment can be added, edited, cleared and survives a relaunch, deterministic historical test data exists for reproducing failures, and records written before comments existed still load. | PersistenceTests, MatchRecordTests |

## Every other requirement the code can prove

| ID | criterion | test classes |
|---|---|---|
| ELEC-003 | Solo play makes no network call. | SoloMatchTests, BackendTests |
| ELEC-005 | Every screen is dark and starry. | AccessibilityCatalogTests |
| ELEC-006 | The app does less when the system reports serious or critical heat (code only; device behaviour UNMEASURED). | ThermalPolicyTests, ThermalMonitorTests |
| ELEC-001 | The energy log samples and exports thermal, Low Power Mode, CPU and memory data (it is not a wattmeter; 5 W / 7 W UNMEASURED). | EnergyLogTests |
| ELEC-010 | A match in progress is saved after every move and resumes exactly, shot for shot. | PersistenceTests, RulesExtensionTests |
| ELEC-009 | The backend client exists and is off by default. | BackendTests |
| MECH-002 | Finger, Apple Pencil and pointer share one hit-testing path. | BoardGeometryTests |
| SOFT-002 | A full solo game can be played to a win and to a loss. | SoloMatchTests, AIRobustnessTests |
| SOFT-003 | A full online match is played over the transport with turn sync. | OnlineMatchTests |
| SOFT-004 | The on-device model opponent plays, and falls back to CrissCross when unavailable or wrong. | OpponentTests |
| SOFT-006 | The GameAI protocol offers nextShot(on:rng:). | RulesExtensionTests, GameAITests |
| SOFT-007 | CrissCross hunts on the checkerboard and finishes wounded ships. | GameAITests, OpponentTests |
| SOFT-009 | Skill levels 0 to 10 choose and tune the opponent. | SoloSettingsTests, OpponentTests |
| SOFT-010 | The same seed replays a whole match shot for shot. | AIRobustnessTests, PersistenceTests |
| SOFT-011 | Invalid moves throw and change nothing. | GameStateTests, SoloMatchTests, OnlineMatchTests |
| SOFT-012 | No opponent ever reads a hidden ship. | AIRobustnessTests, OpponentTests |
| SOFT-013 | Seven ships, lengths 2 to 5, I / X / T / Y footprints, no overlap, in bounds, placed by the AI or by hand. | FootprintTests, GameStateTests |
| SOFT-016 | LocalFoundationModelAI conforms to GameAI as a drop-in for CrissCross. | OpponentTests |
| SOFT-018 | AiCarey and AiBlaze learn from the match history. | OpponentTests |
| SOFT-019 | Friend invites unlock on the first solo victory and stay unlocked. | PersistenceTests |
| SOFT-020 | AI determinism, shot legality and full games. | GameAITests, AIRobustnessTests, SoloMatchTests |
| SOFT-021 | Every finished solo match is recorded. | MatchRecordTests, PersistenceTests |
| SOFT-023 | A 2D-only match is played on layer 0. | RulesExtensionTests, FootprintTests |
| SOFT-026 | Source files follow the comment convention. | CommentConventionTests |
| INTE-003 | Shape and label, never colour alone. | AccessibilityTests |
| INTE-004 | Every cell and every control has a VoiceOver label and hint; cells count from 1. | AccessibilityTests, AccessibilityCatalogTests |
| INTE-006 | Cell glyphs follow Dynamic Type without overflowing. | BoardGeometryTests |
| INTE-007 | Finger and Pencil place ships and call shots interchangeably. | BoardGeometryTests, FootprintTests |
| INTE-008 | Panes arrange by size class and geometry and always fit. | BoardGeometryTests, BoardLayoutTests |
| INTE-009 | The VoiceCommand seam exists on the view model. | VoiceParserTests, VoiceMatchTests |
| INTE-010 | Siri intents run the same commands. | VoiceMatchTests |
| INTE-011 | Only debug builds mention a sandbox tester account. | BuildEnvironmentTests |
| INTE-012 | The online lobby plays a match to the end and handles cheating and disconnects. | OnlineMatchTests |
| SYSA-002 | The app version is a calendar version. | ProjectConfigTests |
| SYSA-004 | Leaderboards and achievements are defined and reported through GameKit. | GameCenterReportingTests |
| SYSA-005 | The v2028 backend client is off by default. | BackendTests |
