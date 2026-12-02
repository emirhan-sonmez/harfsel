# Harfsel multiplayer (Yarış) — specification

Three players play the **same words at the same time** (same seed, same start instant). Each device runs the normal engine locally; the server only matches players, relays live progress for display, verifies every final log by replay, ranks the match and pays trophies and coins. No turn taking, so latency never affects fairness.

## Match format (`GameMode.match`)

- Same phases as solo: stage 1 (5 × 4 letters + lock word 1), stage 2 (5 × 5 letters + lock word 2), stage 3 (120 s Zamana karşı).
- No stage thresholds: everybody plays all three stages.
- After stage 3 the run finishes with `finalScore = kasa` (phase `finished(matchComplete)`). No final ladder, no super word.
- Stage result phases still need a `continue` event; in a match the client sends it automatically 3000 ms after entering the result phase (the player may tap earlier).
- `RunLog` gains an optional key `"m"`: `"match"` for match runs; absent means solo. The engine and the Python port take the mode from the log.

## Lobby and bots

- `POST /v1/mp/join` puts the player in the open lobby (or opens one). A lobby holds 3 seats.
- When the lobby is full, or **15 s** after it opened (`LOBBY_FILL_MS = 15000`), empty seats are filled with bots and the match is created.
- Bots are server-side players: they play the real engine via the Python port of `BalanceBot` with the match seed, so their scores and timings are genuine. Bot skill follows the average trophies of the humans in the lobby (low trophies → weaker bots). Bot nicknames come from a fixed Turkish nickname list and are marked `bot: true` in API responses (the app shows them like normal opponents, but the server never pays rewards for them).
- Matchmaking v1: one global queue; if more than one lobby is open, a new player joins the lobby whose average trophies is closest to theirs.
- A match starts at `startAt = created + 4000 ms` (countdown on clients). The client's run clock `t = 0` is `startAt` (converted with the server clock offset from `serverNow`).

## Live progress and live boards

- Every 600 ms each client posts its progress (`stage`, `phase`, `kasa`, `wordsSolved`, `board`) and gets everybody's latest progress back. Progress is display only, never trusted for rewards.
- `board` is the player's current word as a mini board: `{"len": 5, "rows": ["ccpaa", "xxxxx"], "typing": 3, "lock": false}`. Each row is one evaluated guess as state letters (`c` correct, `p` present, `a` absent, `x` invalid word); `typing` is how many letters are currently typed in the active row; `lock` is true during a lock word (rows empty, `typing` only). `board` is null between words / in result phases.
- **Letters of opponents are never sent**, only colours and the typing count: all three players solve the same words, so showing letters would give the answers away. The app animates typing as filling tiles and new rows flipping in colour, which gives the live feel without leaking answers.
- Bot progress and board come from the bot's precomputed timeline at `serverNow - startAt`; bot typing is simulated: during the 2400 ms before each bot guess, `typing` grows by one letter every 400 ms up to `len`.

## Finish, results and rewards

- A client posts its full `RunLog` when its run finishes. The server replays it (`mode = match`, seed must equal the match seed, lists hash must match, normal shape and speed checks, and the last event `t` must not be later than `serverNow - startAt + 5000`). A rejected or missing log scores 0.
- The match closes when every human has finished or at `startAt + 15 min`. Bots finish at the end of their timeline.
- Ranking by score, ties broken by earlier finish time.
- Trophies (humans only): 1st +30, 2nd +10, 3rd −12, never below 0. A human who never finishes gets the 3rd place change.
- Coins (sikke), one simple rule for every game: `min(100, floor(points / 100))`. Points = match score; in solo the final score, or the kasa collected so far when the player is eliminated before the final (leaderboard score stays 0 then). No placement bonus: placement is rewarded with trophies.
- Leagues by trophies: Bronz 0–299, Gümüş 300–799, Altın 800–1499, Elmas 1500+.
- Trophies and coins live on the server per device id (authoritative, because a market will spend coins later). The app caches the last profile for offline display.

## API (JSON, all times are server epoch ms)

| Method | Path | Body / query | Response |
|---|---|---|---|
| POST | `/v1/mp/join` | `{deviceId, nickname}` | `{ticket, serverNow}` |
| GET | `/v1/mp/lobby` | `?ticket=` | `{state: "waiting"\|"matched"\|"expired", seats: [{nickname, trophies, bot}], fillAt, serverNow, match?: {matchId, seed, startAt, you: slot, players: [{slot, nickname, trophies, league, bot}]}}` |
| POST | `/v1/mp/leave` | `{ticket}` | 204 (only while waiting) |
| POST | `/v1/mp/progress` | `{matchId, deviceId, stage, phase, kasa, wordsSolved}` | `{serverNow, players: [{slot, nickname, stage, phase, kasa, wordsSolved, finished, score?}]}` |
| POST | `/v1/mp/finish` | `{matchId, deviceId, log}` | `{accepted, score, reason?}` |
| GET | `/v1/mp/result` | `?matchId=&deviceId=` | `{state: "pending"\|"final", serverNow, standings: [{slot, nickname, score, rank, bot}], you?: {rank, trophiesDelta, coinsDelta, trophies, coins, league}}` |
| GET | `/v1/profile` | `?deviceId=` | `{trophies, coins, league, matches, wins, bestSolo}` |
| GET | `/v1/leaderboard` | `?period=trophies` | `{entries: [{rank, nickname, score}], me?}` where score = trophies |

`POST /v1/runs` (solo) responses additionally carry `coinsDelta` and `coins`.

Rate limits: join 30/h per device, progress 3 per second per device, finish 10/h per device.

## App

- Home: new primary button "Yarış" next to "Tek kişilik"; header chip with trophies + league badge and coin balance.
- Lobby screen: three seats filling in, countdown to bot fill ("15 sn içinde rakip bulunmazsa botlar katılır"), cancel button.
- Countdown 3‑2‑1 synced to `startAt`.
- During the match: the normal game screens plus a compact strip with the two opponents: nickname, kasa, live rank and their live mini board (small coloured tiles, ~10 pt each, 5 rows max, shows the latest rows only if space is short). The strip must stay compact on iPhone (one line of two cards, max ~90 pt high); on iPad there is room for larger boards. Your own card is not repeated (you see your board already).
- Results: podium with ranks, scores, trophy and coin changes, league progress bar, "Yeniden yarış".
- Leaderboard: new "Kupa" tab.
- A match cannot be paused: backgrounding for more than 30 s forfeits (score 0) as in solo.
