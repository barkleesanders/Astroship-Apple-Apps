# State machines (census, 2026-12-01)

## 1. GamePhase (Core/GameState.swift) - the match
```
placement --beginBattle() [>=1 ship each side]--> battle --fire() sinks last ship--> over(winner)
```
- placement: only `placeShip` legal (`notInPlacement` otherwise); `fire` throws `notInBattle`.
- battle: only `fire` legal; `placeShip`/`beginBattle` throw `notInPlacement`. `currentTurn` alternates `.me`/`.opponent` after every valid shot; a shot by the side not on turn throws `notYourTurn`.
- over: terminal. No transition back; a rematch is a NEW `GameState` (SoloMatch.shuffleFleets). Verified by `testHitMissSunkAndTurnHandover`, `testCannotPlaceAfterBattleStarts`.
- Invariant added: every placed ship has 2...5 connected cells, so every ship can sink (B1/B2).
- Illegal-transition handling: every illegal call throws and leaves state unchanged (`testInvalidShotsChangeNothing`).

## 2. SoloMatch (ViewModels/SoloMatch.swift) - the driver
```
idle(placement) --shuffleFleets--> placement --startBattle--> myTurn --playerFire(valid)--> aiThinking --AI fires once--> myTurn
                                                         \--> over (either side) --finish(): MatchRecord once--> over
any state --shuffleFleets--> placement (generation++, in-flight AI cancelled)
```
- `isAIThinking` blocks a second player shot (`testAPlayerShotWhileTheAIIsThinkingIsIgnored`).
- The AI turn applies only if `generation` is unchanged AND `phase == .battle` AND `currentTurn == .opponent` (`testAStaleAITurnCannotTouchTheNewMatch`).
- `finishedRecord` is set once; `onFinished` fires exactly once (`testFullMatchesEndWithExactlyOneRecord`).

## 3. GameCenterSDK (Models/GameCenterSDK.swift) - authentication
`notStarted --authenticate()--> connecting --handler(controller)--> signInSheet --dismissed--> authenticated | failed(authenticationAttempted=true)`; `failed --retryAuthentication()--> connecting`. `authenticate()` is idempotent via `hasStarted`. Handler can fire repeatedly as sign-in changes (re-publishes state). Not unit-testable without a Game Center sandbox (UNMEASURED beyond the simulator's observed `GKErrorDomain 3` -> "failed" path, which the lobby screenshot shows with Try again).

## 4. MatchMaking (Models/MatchMaking.swift) - GKMatch
`idle --findOpponent() [authenticated]--> presenting(GKMatchmakerViewController) --didFind--> waiting(expectedPlayerCount>0) --refreshReadiness--> ready(isReady) --disconnect/fail/leaveMatch--> idle`. Cancelled/failed presentation -> idle with a message. `isReady` requires auth, `expectedPlayerCount == 0` and exactly 1 remote player. No test coverage (needs a live GKMatch).

## 5. MoveCodec (Core/MoveCodec.swift) - stateless; decode validates version and bounds. Fully tested.

Gap: there is no state machine joining (3)/(4)/(5) to (1) - the online game loop does not exist (PRD ambiguity #5).
