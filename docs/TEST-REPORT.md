# Test report (SYSA-001)

Generated 2026-12-01T22:03:53-08:00 by scripts/test-report.sh.
Suite: 165 tests, 165 passed, xcodebuild exit 0.

| ID | verdict | classes (passed/ran) | criterion |
|---|---|---|---|
| INTE-001 | PASS | AccessibilityTests 5/5; AccessibilityCatalogTests 4/4; BoardGeometryTests 6/6; SoloMatchTests 8/8 | A colorblind or deaf player can play the full game: no state is told apart by colour alone (INTE-003), every cell and control is announced by VoiceOver (INTE-004), every event is text on screen (INTE-005), and Dynamic Type, Reduce Motion and increased contrast are honoured (INTE-006). |
| INTE-002 | PASS | VoiceParserTests 3/3; VoiceMatchTests 6/6 | The v2026.x releases carry the VoiceCommand seam (INTE-009) and a working Siri path: a spoken phrase becomes a VoiceCommand, the command runs on the match, and the answer is a full sentence. Rows, columns and layers are spoken from 1. Refusals are spoken, not silent. |
| SOFT-005 | PASS | PersistenceTests 11/11; MatchRecordTests 6/6 | Historical test data is preserved with user comments: every finished match is recorded, a comment can be added, edited, cleared and survives a relaunch, deterministic historical test data exists for reproducing failures, and records written before comments existed still load. |
| ELEC-003 | PASS | SoloMatchTests 8/8; BackendTests 2/2 | Solo play makes no network call. |
| ELEC-005 | PASS | AccessibilityCatalogTests 4/4 | Every screen is dark and starry. |
| ELEC-006 | PASS | ThermalPolicyTests 3/3; ThermalMonitorTests 2/2 | The app does less when the system reports serious or critical heat (code only; device behaviour UNMEASURED). |
| ELEC-001 | PASS | EnergyLogTests 4/4 | The energy log samples and exports thermal, Low Power Mode, CPU and memory data (it is not a wattmeter; 5 W / 7 W UNMEASURED). |
| ELEC-010 | PASS | PersistenceTests 11/11; RulesExtensionTests 7/7 | A match in progress is saved after every move and resumes exactly, shot for shot. |
| ELEC-009 | PASS | BackendTests 2/2 | The backend client exists and is off by default. |
| MECH-002 | PASS | BoardGeometryTests 6/6 | Finger, Apple Pencil and pointer share one hit-testing path. |
| SOFT-002 | PASS | SoloMatchTests 8/8; AIRobustnessTests 4/4 | A full solo game can be played to a win and to a loss. |
| SOFT-003 | PASS | OnlineMatchTests 18/18 | A full online match is played over the transport with turn sync. |
| SOFT-004 | PASS | OpponentTests 13/13 | The on-device model opponent plays, and falls back to CrissCross when unavailable or wrong. |
| SOFT-006 | PASS | RulesExtensionTests 7/7; GameAITests 9/9 | The GameAI protocol offers nextShot(on:rng:). |
| SOFT-007 | PASS | GameAITests 9/9; OpponentTests 13/13 | CrissCross hunts on the checkerboard and finishes wounded ships. |
| SOFT-009 | PASS | SoloSettingsTests 7/7; OpponentTests 13/13 | Skill levels 0 to 10 choose and tune the opponent. |
| SOFT-010 | PASS | AIRobustnessTests 4/4; PersistenceTests 11/11 | The same seed replays a whole match shot for shot. |
| SOFT-011 | PASS | GameStateTests 14/14; SoloMatchTests 8/8; OnlineMatchTests 18/18 | Invalid moves throw and change nothing. |
| SOFT-012 | PASS | AIRobustnessTests 4/4; OpponentTests 13/13 | No opponent ever reads a hidden ship. |
| SOFT-013 | PASS | FootprintTests 13/13; GameStateTests 14/14 | Seven ships, lengths 2 to 5, I / X / T / Y footprints, no overlap, in bounds, placed by the AI or by hand. |
| SOFT-016 | PASS | OpponentTests 13/13 | LocalFoundationModelAI conforms to GameAI as a drop-in for CrissCross. |
| SOFT-018 | PASS | OpponentTests 13/13 | AiCarey and AiBlaze learn from the match history. |
| SOFT-019 | PASS | PersistenceTests 11/11 | Friend invites unlock on the first solo victory and stay unlocked. |
| SOFT-020 | PASS | GameAITests 9/9; AIRobustnessTests 4/4; SoloMatchTests 8/8 | AI determinism, shot legality and full games. |
| SOFT-021 | PASS | MatchRecordTests 6/6; PersistenceTests 11/11 | Every finished solo match is recorded. |
| SOFT-023 | PASS | RulesExtensionTests 7/7; FootprintTests 13/13 | A 2D-only match is played on layer 0. |
| SOFT-026 | PASS | CommentConventionTests 4/4 | Source files follow the comment convention. |
| INTE-003 | PASS | AccessibilityTests 5/5 | Shape and label, never colour alone. |
| INTE-004 | PASS | AccessibilityTests 5/5; AccessibilityCatalogTests 4/4 | Every cell and every control has a VoiceOver label and hint; cells count from 1. |
| INTE-006 | PASS | BoardGeometryTests 6/6 | Cell glyphs follow Dynamic Type without overflowing. |
| INTE-007 | PASS | BoardGeometryTests 6/6; FootprintTests 13/13 | Finger and Pencil place ships and call shots interchangeably. |
| INTE-008 | PASS | BoardGeometryTests 6/6; BoardLayoutTests 3/3 | Panes arrange by size class and geometry and always fit. |
| INTE-009 | PASS | VoiceParserTests 3/3; VoiceMatchTests 6/6 | The VoiceCommand seam exists on the view model. |
| INTE-010 | PASS | VoiceMatchTests 6/6 | Siri intents run the same commands. |
| INTE-011 | PASS | BuildEnvironmentTests 2/2 | Only debug builds mention a sandbox tester account. |
| INTE-012 | PASS | OnlineMatchTests 18/18 | The online lobby plays a match to the end and handles cheating and disconnects. |
| SYSA-002 | PASS | ProjectConfigTests 1/1 | The app version is a calendar version. |
| SYSA-004 | PASS | GameCenterReportingTests 5/5 | Leaderboards and achievements are defined and reported through GameKit. |
| SYSA-005 | PASS | BackendTests 2/2 | The v2028 backend client is off by default. |

39 of 39 acceptance rows PASS.
