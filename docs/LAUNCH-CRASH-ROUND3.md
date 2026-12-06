# Round 3: launch crash report (2026-12-05)

Report: "the first time I tried to compile and run the new AI code I got errors and a simulator crash after 0.5 seconds. I think I know how to fix the Game Center entitlement but I don't think the app should be crashing from that." No error text or screenshot reached us.

## What was reproduced, and what was not

Toolchain: Xcode 27.2 (27B52), iOS 27.2 simulator runtime 24B8117, macOS 27.2.1. Base: fork `main` 363d814. Every run started from a clean derived-data folder and a fresh simulator container (`scripts/launch-smoke.sh` uninstalls first).

| Configuration | Result |
|---|---|
| Debug, iPhone 17 Pro simulator, default signing (as a first-time user builds it) | Build succeeded, 0 errors, 2 deprecation warnings (`CLGeocoder`). **No crash**: alive after 10 s, 0 crash reports, lobby shown with "You're not signed in to Game Center". |
| Same, with the entitlements file wired | No crash. |
| iPad Pro 13-inch (M5) simulator | No crash. |
| Debug, attached to lldb from the first instruction (as Xcode Run does) | No stop, no crash; process alive 40 s. |
| Corrupt saved state (garbage, `{}`, wrong types, bad progress file) | No crash. |

**The launch crash was not reproduced.** The signature (exception type, reason, top frames) therefore cannot be quoted, and this document does not claim a root cause for it. Evidence about the Game Center path that was measured:

- The entitlements file existed but no build setting referenced it (`CODE_SIGN_ENTITLEMENTS` absent); the built binary contained no `com.apple.developer.game-center`. So the shipped state already is "entitlement missing", and in the simulator that state does not crash.
- GameKit's authenticate handler fired on the main queue with `GKErrorDomain Code=6` about 10 s after simulator boot; `gamed` logged `_gkMapAccountsWithBlock: timed out waiting for accountsd after 10s` first. Until that answer the lobby read "Connecting to Game Center…" with no Try again button.
- Crash reports present on the machine at the time (`SettingsSearchReindexService`, `AppIntentsLiveEntityService`) are Apple simulator services trapping in `XPCPeerRequirement.hasEntitlement`; the first was written at 17:07:20, before the app was installed (17:08:00). They are environmental, not the app.

Paths that cannot be exercised on this machine: a simulator signed in to a real Game Center account (GameKit then hands the app a sign-in view controller), a device, and a host where the on-device model is available. These stay UNMEASURED.

## Hardening done anyway (the principle: Game Center must never crash the app)

| Call site | Change | Test |
|---|---|---|
| `GameCenterSDK` auth handler | GameKit now sits behind `GameCenterBackend`. The handler copies values, never touches app state, and hops to the main actor explicitly. | `GameCenterSignInTests` (background-thread delivery with a positive control, sign-in screen, sign-out after sign-in) |
| No answer from GameKit | A 15 s watchdog moves the lobby from "Connecting…" to the not-signed-in state with Try again; a late answer still wins; Try again re-arms it. | `testSilentGameKitIsGivenUpOnAndTryAgainIsOffered`, `testAnAnswerThatArrivesAfterTheWatchdogStillWins`, `testTryAgainAsksTheBackendAgainAndRearmsTheWatchdog` |
| App rejected by Game Center (unregistered ID, missing entitlement) | Plain sentence saying solo play still works; raw reason kept in `errorMessage`. | `testAppRejectedByGameCenterIsExplainedNotEchoed` |
| `MatchMaking` | Signed-in checks use the backend, so a signed-out lobby reports instead of opening matchmaking. | `GameCenterMatchmakingGuardTests` |
| `GameSession.startOnlineMatch` | IDs come from the signed-in snapshot through `OnlineIdentity.pair`; missing, empty or identical IDs refuse to start. | `OnlineIdentityTests` |
| `GameKitReporter` (leaderboards, achievements) | Already guarded and error-returning; locked in. | `GameCenterReportingResilienceTests` |
| Entitlement | `CODE_SIGN_ENTITLEMENTS` set for the app target, Debug and Release. | `GameCenterEntitlementWiringTests` |
| All GameKit files | No `fatalError`, `try!`, `as!`, `precondition` (scanned). Only `GameCenterBackend.swift` may install the authenticate handler. | `testGameKitFilesContainNoDeliberateTraps`, `testOnlyTheBackendTouchesGameKitSignIn` |

Lighter audit of the other launch-time subsystems: Foundation Models is touched only when a match with the model opponent starts (never at launch) and falls back to CrissCross on any failure; `ThermalMonitor` only reads `ProcessInfo`; match restore deletes anything it cannot decode (tested, plus the four corrupt-file launches above); App Intents are declarative metadata. No launch-path trap found.

## Forcing failure in a debug build

`-AstroshipGameCenter not-signed-in | unavailable | silent` replaces GameKit with a failing backend (Debug configuration only; the type and the argument check sit inside `#if DEBUG`, checked by a test). Example:

```
xcrun simctl launch <udid> <bundle-id> -AstroshipGameCenter silent
```

## Launch smoke

`scripts/launch-smoke.sh <udid> <App.app> <label> [out-dir] [seconds]` installs into a fresh container, launches, requires the same pid for N seconds, saves a screenshot, and fails on any new crash report for the app (exit 0/1/2). It was proven able to fail: killing the app 4 s in gives `NOT RUNNING`, exit 1.

## Known consequence of wiring the entitlement

`com.apple.developer.game-center` is a restricted entitlement. Simulator builds are unaffected. A macOS or device build now needs a provisioning profile for the bundle ID on a team that has Game Center enabled; with the placeholder bundle ID `devplaceholder.*` Xcode reports "No profiles ... were found". Before this change the same macOS build already failed on a machine without a Mac Development certificate, so this adds a requirement rather than breaking a working build.
