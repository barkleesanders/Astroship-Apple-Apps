# Game Center dashboard setup (SYSA-004, external step)

The app reports these IDs through GameKit (`Services/GameCenterReporting.swift`). They must exist in App Store Connect
for the app's real bundle ID before scores and achievements show up. This cannot be done from code, and the bundle ID is
still the placeholder `devplaceholder.<id>.Astroship-Apple-Apps`, so it is **not done** (UNMEASURED against the live service).

| Kind | ID | Settings |
|---|---|---|
| Leaderboard | `astroship.leaderboard.fewest-shots` | Classic, integer, sort **low to high**, "Fewest shots to win" |
| Leaderboard | `astroship.leaderboard.solo-wins` | Classic, integer, sort **high to low**, "Solo victories" |
| Achievement | `astroship.achievement.first-victory` | 10 points, "Win a solo match." |
| Achievement | `astroship.achievement.ten-victories` | 25 points, "Win ten solo matches." |
| Achievement | `astroship.achievement.beat-level-10` | 50 points, "Beat a level 10 computer opponent." |

Game Center allows 1,000 achievement points in total; these use 85. Debug builds sign in with a sandbox tester account.
