# DEBUG REPORT - Astroship-Apple-Apps (2026-12-01)

Baseline (49d5d18, unmodified): `xcodebuild build` generic iOS Simulator = BUILD SUCCEEDED, ~16 warnings. **No test target existed**, so the 9 tests in `AstroshipTests/GameAITests.swift` had never run; with a target added they pass (9/0). Toolchain: Xcode 27.2, iOS 27.2 simulator (iPhone 17 Pro).
Severity: S1 = wrong behaviour users/peers can trigger, S2 = build/platform/compliance failure, S3 = robustness/hygiene.

## Confirmed bugs (named mechanism + evidence) - all FIXED on the branch

| # | Sev | Mechanism | Evidence | Fix |
|---|---|---|---|---|
| B1 | S1 | `GameState.placeShipOnGrid` (GameState.swift) only checked `cells.count == asset.length`. A ship with `length 0` and `cells []` was accepted; `PlacedShip.isSunk` is false for an empty cell list, so `opponentShips.allSatisfy(\.isSunk)` can never become true: **the match can never end.** Lengths 1, 6, 9 were also accepted (PRD SOFT-013: 2-5). | Probe test on baseline code: both real ships sunk, `isGameOver=false` (`PROBE zero-length: isGameOver=false opponentRealShipSunk=true`); length-9 ship: `XCTAssertThrowsError failed: did not throw`. | `invalidShipLength` check against `SHIP_CONSTANTS` 2...5 before any state change. `GameStateTests.testZeroLengthShipCannotMakeTheGameUnwinnable`, `testShipLengthOutsideTwoToFiveIsRejected`. |
| B2 | S1 | Same function had no connectivity check: any N cells anywhere (e.g. (0,0,0) and (13,9,3)) formed a "ship". A peer/AI/UI could place scattered "ships". | Code reading (no `isConnected` existed; added now); reject test `testDisconnectedShipIsRejected` (face-touch only, diagonal rejected). Note: my first probe for this case was a false negative (it collided with the length-9 ship) - confirmed by code, not by that probe. | `GameStateError.disconnectedShip`, flood fill over the 6 face neighbours. T and depth-running shapes still accepted (`testBentAndDepthShapesAreAccepted`). |
| B3 | S2 | `GameCenterSDK.swift:25` `import UIKit` unconditionally, while the target declares `SUPPORTED_PLATFORMS = ... macosx ...` and PRD MECH-001 requires macOS 27. | `xcodebuild -destination platform=macOS` on baseline: `error: Unable to resolve module dependency: 'UIKit'`, exit 65. visionOS simulator: BUILD SUCCEEDED. | `Models/PlatformController.swift` (`PlatformControllerHost`, UIKit/AppKit), `ENABLE_OUTGOING_NETWORK_CONNECTIONS=YES` for the sandboxed Mac build. After: iOS, macOS, visionOS all BUILD SUCCEEDED. |
| B4 | S2 | `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` makes every unannotated type main-actor isolated, including the pure Core value types. | Baseline log: `main actor-isolated conformance of 'GridPoint' to 'CustomStringConvertible' cannot be used in nonisolated context; this is an error in the Swift 6 language mode` (GameState.swift:93/95/101) and the same for `Equatable`. It also made PRD SOFT-015 (AI shot selection off the main thread) impossible without crossing actors. | `nonisolated` on all Core value types/protocol/AIs. Warnings gone; `SoloMatchTests.testTheAIChoosesItsShotOffTheMainThread` (0 of 4 AI calls on main). |
| B5 | S1 | `MyApp.swift` rooted the app in `StarryTestView` (a self-labelled TEMP smoke test): the lobby, Game Center sign-in (INTE-011) and `GameSession` were unreachable, and there was no solo game at all (SOFT-002). | Source (MyApp.swift on baseline); runtime screenshot after fix shows lobby -> Play Solo -> battle on iOS 27.2. | MyApp starts `ContentView().gameCenterConnection()` exactly as GameCenterSDK/ContentView document; TEMP view deleted per its own revert note. |
| B6 | S2 | `MARKETING_VERSION = 1.0` in all configs vs PRD SYSA-002 (calendar versions, v2026.0 MVP) and architecture doc Phase 0. | pbxproj. | 2026.0; `ProjectConfigTests.testAppVersionIsACalendarVersion`. |
| B7 | S3 | `GameSession.receivedMessages` grew without bound; a peer can send messages as fast as the network allows. | Code (append only, never trimmed); `MoveCodecTests.testGameSessionLogIsBoundedSoAPeerCannotGrowItWithoutLimit`. | Cap 200 (a match is at most 560 shots). |
| B8 | S3 | `DumbScanAI.nextShot` / `CrissCrossAI.hunt` used `randomElement(...)!`: if no unknown cell is left (game over; or cells revealed by the future radar, SOFT-024) the app traps. | Code (GameAI.swift old lines 130, 198). Not reachable in today's loop (a trap cannot be caught by XCTest), so this is *latent*. | Return an off-board point that `GameState.fire` rejects (SOFT-011). `AIRobustnessTests.testAIsDoNotTrapWhenTheBoardHasNoUnknownCells`. |
| B9 | S3 | `MatchMaking.swift` GKMatch/GKPlayer captured in `@Sendable` closures (5 sites) and deprecated `onChange(of:perform:)`. | Baseline warnings. | `nonisolated(unsafe)` hand-offs with comment, two-parameter `onChange`. Build is warning-free except B-open-1. |
| B10 | S1 (found at runtime) | In my new solo screen a `scaledToFill()` image was a ZStack child, so the whole view laid out ~2.8x wider than the display and the grids were cropped. | Simulator screenshot (smoke-placement.png vs smoke-placement4.png). | `.background { }` + measured cell size (`BoardView.cellSize(fitting:)`, `BoardLayoutTests`). |

## Candidates / open (NOT changed) - with reason
| # | Sev | Item | Why left |
|---|---|---|---|
| C1 | S3 | `Models/User.swift`: `UserAsset` + US/CA/MX/JP/DE phone validators are referenced nowhere (rg census), and use `CLGeocoder` (deprecated iOS/macOS 26, the only 2 warnings left). The architecture doc calls it unrelated to the game. | Looks like owner WIP / a different product. Deleting is a product call; reversible with git. |
| C2 | S3 | `GridAsset` (Grid.swift) is dead code: nothing constructs it; `GameState` owns grids. Imports of SwiftData/DeveloperToolsSupport in Grid.swift, Ship.swift, User.swift are unused. | Same; left for the owner. |
| C3 | S3 | `AppIcon.appiconset`: the file named "Light Mode Icon v2.png" is assigned to the **tinted** appearance slot. | CANDIDATE: could be intentional; art decision. |
| C4 | S3 | `ContentView` shows "Astroship" twice (large title + nav title) - visible in the lobby screenshot. | Cosmetic; PROJ-005 says Carey reviews UX. |
| C5 | S3 | `ContentView` ships a "Send test shot (7,5,0)" debug panel in the user-facing lobby. | Documented in the file as a link check; gate or remove when online play lands. |
| C6 | S3 | `MatchMaking.leaveMatch()` then `report()` on disconnect: `statusMessage` "You left the battle." is overwritten by the disconnect text - benign ordering, not a bug. | Verified by reading only; no Game Center sandbox available. |
| C7 | S2 | Scene lifecycle (iOS 27 mandate): `ios-scene-lifecycle-check.sh` exit **4 NOT APPLICABLE** (no Info.plist file; it is generated). Not a pass. Measured instead: built Info.plist has `UIApplicationSceneManifest` and the app launched on the iOS 27.2 simulator without the launch crash. | SwiftUI `@main App` is scene-based by construction. A real-device iOS 27 launch is still UNMEASURED. |
| C8 | S3 | Online play is not wired: `GameSession.handleIncoming` logs moves, never applies them to a `GameState` (no turn sync, no result exchange). | Blocked by PRD ambiguity #5 (hidden-information protocol), see PRD-GAP-MAP. |
| C9 | S3 | `placeShip` allows ships touching each other and `beginBattle` only needs >= 1 ship per side (PRD: 7). | PRD does not forbid touching; the view layer places 7. Left as specified by the file header. |

## Sweeps run
- crashes / force unwraps / `try!` / `as!` / `fatalError`: only the two in B8 (`rg`, positive control: the pattern matched them).
- retain cycles: `GameSession`/`SoloMatch` closures use `[weak self]`; `MatchMaking.shared`/`GameSession.shared` singletons never deallocate by design.
- concurrency: B4, B9; `SoloMatch` generation counter prevents a stale AI turn landing on a new match (`testAStaleAITurnCannotTouchTheNewMatch`).
- broken/empty tests: none; the 9 existing tests were un-runnable (no target), not broken.
- TODO/FIXME: 12 occurrences, all owner design notes (Ship.swift, Grid.swift, User.swift, GameAI.swift); none touched.
- accessibility gaps: see PRD-GAP-MAP INTE-004/006.
- Mutation check: a deliberately cheating AI (prefers cells holding an unhit ship) FAILS `testShotsDoNotDependOnWhereUnhitShipsAreHidden` - the SOFT-012 test is armed.

## Round 2 findings (2026-12-01)

Method: every new module was written test-first or tested at once; the bugs below were found by those tests or by running the app.

| # | Severity | Mechanism | Evidence | Status |
|---|---|---|---|---|
| B11 | S2 | `BoardGeometry.cell(at:)` converted `floor(x / pitch)` to `Int` before range checks: an infinite or NaN touch location traps ("Double value cannot be converted to Int") | `testPointsOutsideTheGridMapToNothing` crashed the test host with SIGTRAP at `BoardGeometry.swift:21` (diagnostic report 21:55:50); fixed by comparing as CGFloat first; the test now includes NaN, ±infinity and 1e300 | fixed |
| B12 | S2 | A protocol-extension default (`GameAI.chooseShot`) inherited the module's MainActor default isolation, so the AI's shot selection ran on the main thread again, undoing SOFT-015 | `testTheAIChoosesItsShotOffTheMainThread` failed (4 of N calls on main); fixed with `nonisolated extension` | fixed |
| B13 | S3 | Lobby showed the title twice (navigation title + a header) | simulator screenshot | fixed |
| B14 | S3 | VoiceOver labels were 0-based ("Row 0") | `AccessibilityTests` expectations changed with D-04 | fixed |
| B15 | S2 | A peer could send a version 1 envelope carrying a version 2 message kind | `testVersionOneEnvelopeCannotCarryAVersionTwoKind` | prevented in `MoveCodec.decode` |

Not bugs, but verified: the lying-peer cases of the online protocol are caught (OnlineMatchTests), and a corrupt save file is discarded rather than crashing.

Still open (unchanged from round 1, not in scope): `Models/User.swift` phone validators are dead code and the only remaining compiler warnings (`CLGeocoder` deprecated);
`GridAsset` is unused. Scene lifecycle on a real device is UNMEASURED.
