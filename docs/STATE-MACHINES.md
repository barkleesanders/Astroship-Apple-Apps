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

## Round 2 additions

### OnlineMatch (`ViewModels/OnlineMatch.swift`, D-02)

```
placing --commit(fleet) [legal, 7 ships]--> awaitingOpponentCommitment --peer commit received--> battle
battle --my fire (my turn, no shot in flight)--> [shot in flight] --shotResult(valid)--> battle (turn passes)
battle --I sink their 7th ship (defeated, 7 sunk adds up)--> revealing
battle --their last-ship shot sinks mine--> revealing (I send reveal)
revealing --both reveals verified--> finished(verified)
any non-finished --illegal message / failed verification--> finished(cheatingDetected)
battle|awaiting --surrender--> finished(surrendered)
any non-finished --peerDisconnected--> finished(disconnected)
```
Illegal means: shot out of turn or when not in battle, a second commitment, a result for a shot that was never fired,
`defeated` that disagrees with the count of sunk ships, a reveal outside `revealing`, a reveal that fails hash / legality / replay.
Every transition is covered by OnlineMatchTests; the verification is mutation-checked (disabling `verify` fails three tests).

### SoloMatch persistence (ELEC-010, D-17)

`placement -> (save) -> battle -> (save after every shot and AI reply) -> over -> (save cleared, MatchRecord written)`.
On launch a saved match reopens; if it was the computer's turn, `resume()` lets the computer fire. A corrupt or newer-version save is deleted.

### PlacementModel (SOFT-013)

`ship k of 7 (shape, orientation) --place(anchor) [legal]--> ship k+1`; `undo` rebuilds from the remaining plans; `complete` at 7.
