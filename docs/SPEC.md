# Harfsel — game specification (source of truth)

Harfsel is a Turkish word guessing game for iPhone and iPad. One run = three stages and a final.
Everything is original: name, look, colours, sounds, copy. Never mention any TV show in code, UI or store text.

UI language: Turkish. Code identifiers: English. No code comments anywhere (project rule).

## Letters and text

- Alphabet (29): `a b c ç d e f g ğ h ı i j k l m n o ö p r s ş t u ü v y z`.
- All words are stored lowercase NFC. Display is uppercase with Turkish rules: `i → İ`, `ı → I`.
- `TurkishText.normalize(_:)` lowercases with Turkish rules (`I → ı`, `İ → i`), maps `â→a`, `î→i`, `û→u`, strips everything that is not in the alphabet. It never uses `Locale`-dependent APIs.
- `TurkishText.display(_:)` uppercases with Turkish rules.

## Guess evaluation

- `Evaluator.evaluate(guess:answer:) -> [LetterState]`, `LetterState = .correct | .present | .absent`.
- Standard two-pass algorithm with duplicate handling: first mark exact matches, then mark `present` only while unmatched counts of that letter remain.
- A guess is valid when its length equals the answer length and it is in the valid list for that length (answers are always valid). A full-length guess that is not in the valid list **consumes an attempt**: it is added as a row whose letters are all `LetterState.invalid` (shown red), gives no letter information (keyboard colours and hint row unchanged) and earns nothing. If it was the last attempt the word fails. A guess of the wrong length is ignored (UI prevents it).
- The first letter of the answer is always shown. After every guess, all letters known in their correct position are shown pre-filled as hints on the next row (the player may overwrite them).

## Run structure

| Phase | Content | Timer | Pass rule |
|---|---|---|---|
| Stage 1 | 3 words, 4 letters, 5 attempts each | 45 s per word | stage score ≥ 330 |
| Lock word 1 | 1 word, 9–10 letters | reveal clock | adds to stage 1 score |
| Stage 2 | 3 words, 5 letters, 5 attempts each | 60 s per word | stage score ≥ 570 |
| Lock word 2 | 1 word, 10–11 letters | reveal clock | adds to stage 2 score |
| Stage 3 (Zamana karşı) | 4 and 5 letter words alternating, 5 attempts each, unlimited count | 120 s total | none |
| Final | ladder 4 → 5 → 6 letters, optional 7-letter super word | 90 s total for the ladder, 60 s for super | — |

Failing a stage threshold ends the run ("Elendin"); the run then scores its kasa (`finalScore = kasa`, it counts for the leaderboard). Total score (kasa) = sum of stage 1, 2, 3 scores.

All numbers live in one `GameConfig` value so they can be tuned; the values above are the defaults.

### Word scoring (stages 1–2)

- Base: 4 letters 100, 5 letters 150.
- Attempt bonus (attempt 1…5): 60%, 45%, 30%, 15%, 0% of base.
- Speed bonus: `round(0.40 * base * remainingMs / wordTimeMs)`.
- Word not found (5 attempts used or timer expired): 0 points, answer is revealed.
- **Word gap** (stages 1–2 only): after a word ends (solved or failed), the next word starts `wordGapMs = 1800` later (`puzzle.wordStartMs = t + 1800`, its deadline counts from there). Guesses with `t < wordStartMs` are ignored. During the gap the app keeps showing the finished word (solved row, or the answer row in green when failed). Stage 3 and the final ladder have no gap (global timers); there the app shows the missed answer in a banner over the next word for 2 s.
- Score is an integer; round half up.

### Lock word (kilit kelime)

- Starts with a **clue phase** of `lockClueMs = 3000`: the app shows a short Turkish clue (from `App/Resources/lock-clues.tsv`, `word<TAB>clue`) over empty boxes, the value stays at maxValue and guesses are allowed. The reveal clock starts after the clue phase (`lock.startTimeMs = entry t + 3000`).
- Shown as a row of empty boxes of the word length. Every 1500 ms one more letter is revealed at its real position, in a seeded random order. The first letter is never revealed first; reveal order is a seeded permutation of positions.
- Value at time t: `round(maxValue * hiddenCount / length)`, where hiddenCount = letters not yet revealed. maxValue: lock 1 = 300, lock 2 = 450.
- The player can submit any number of full-length guesses. Wrong guess: 2000 ms input lockout, no point penalty. Correct guess: earns current value.
- When the last letter would be revealed, the lock word ends with 0.
- **Typing hold**: the app sends `lockHold` (event `{"t", "e": "lockHold"}`) on every key press in a lock word. Each hold pauses the reveal clock (reveals and value decay) for `lockHoldMs = 800` from its `t` (a new hold restarts the 800 ms window, pauses never stack). Total paused time per lock word is capped at `lockHoldCapMs = 10000`. Holds during the clue phase are ignored. The lock deadline (last reveal) moves later by the paused time. Model: the lock keeps an effective reveal clock that starts at `-lockClueMs` at entry and advances with event time except inside hold windows; revealed count = `max(0, clock) / lockRevealIntervalMs`.
- Lock words do not have to be in the valid list check (they are taken from the lock list, guesses are compared directly after normalization).

### Stage 3 (Zamana karşı)

- One global 120 s timer. Words alternate 4, 5, 4, 5…
- Score per found word: base + attempt bonus (no speed bonus).
- "Pas" skips the current word, costs 5 s from the global timer, 0 points.
- When the timer ends the current word is lost.

### Final

- Kasa K = total score. Levels: L0 = 0, after 4-letter word = K/2, after 5-letter = K, after 6-letter = 2K (integers, round half up).
- Ladder uses one 90 s timer shared by the three words; 5 attempts per word.
- After each found word the player chooses "Kasayı al" (bank, run ends) or "Devam".
- Failing a ladder word (attempts exhausted or timer end): final score = half of the last secured level; failing the very first word gives K/4.
- After the 6-letter word the player may take the super word (7 letters, 5 attempts, its own 60 s timer): found → score doubles, not found → score halves. Or bank.
- Final score = leaderboard score.

## Rule versions

`RunLog.v` selects the rule set the run was played with; the server replays each version with its own config so older app builds keep working:

| v | rules |
|---|---|
| 1 | 5 words per stage 1–2, thresholds 550/950, no word gap, no typing hold, eliminated runs score 0 |
| 2 | v1 + 1800 ms word gap |
| 3 | current: 3 words per stage 1–2, thresholds 330/570, word gap, typing hold, eliminated runs score their kasa |

All version differences are fields of `GameConfig` (`stage1WordCount`, `stage2WordCount`, thresholds, `wordGapMs`, `lockHoldMs` (0 = holds ignored), `lockHoldCapMs`, `eliminatedKeepsKasa`).

## Determinism and replay (anti-cheat)

- `SeededRandom` = SplitMix64 over a UInt64 seed. Word picking: `index = next() % count`, re-draw on a word already used in this run.
- The engine is a pure reducer: `RunEngine.reduce(state, event) -> RunState`. No clocks, no randomness outside the seed. Time comes only from event timestamps `t` (ms since run start).
- `RunEvent` cases: `start`, `guess(text)`, `timeout`, `skip`, `bank`, `continue`, `superAccept`, `superDecline`, `lockGuess(text)`, `lockTick` (UI sends this when it wants the engine to update reveals; reveals are computed purely from t).
- Every event has `t: Int` (ms). Events with t lower than the previous event are rejected.
- `RunLog` (Codable JSON): `{ "v": 1, "lists": "<12 hex sha256 of all word files>", "seed": "<UInt64 as decimal string>", "events": [ {"t": 0, "e": "start"}, {"t": 4210, "e": "guess", "s": "kale"}, … ], "score": 12345 }`.
- The server replays the log with a port of the same engine and stores only its own computed score. `docs/vectors/*.json` hold golden runs (log + expected state summary) generated by the Swift tests; the server port must pass them.

## Word lists

Under `Packages/HarfselKit/Sources/HarfselKit/Resources/words/`:

- `valid-4.txt … valid-7.txt`: every acceptable guess (dictionary headwords, verbs as infinitives allowed, no proper nouns, no abbreviations).
- `answer-4.txt … answer-7.txt`: common, family friendly words people know; subset of valid lists.
- `lock-9.txt … lock-12.txt`: common, family friendly long words for lock words.
- One word per line, lowercase NFC, sorted with plain byte order, no duplicates, only alphabet letters.
- Sources and licences are recorded in `docs/WORDS.md`; attribution appears on the in-app "Hakkında" screen.

## App screens (v1)

1. Ana sayfa: logo, "Oyna", "Nasıl oynanır", "Liderlik", "Ayarlar", best score.
2. Oyun: stage header (stage name, stage score / threshold progress bar, timer ring), 5-row grid, Turkish Q keyboard (E R T Y U I O P Ğ Ü / A S D F G H J K L Ş İ / ⏎ Z C V B N M Ö Ç ⌫), key colouring by best known state.
3. Kilit kelime: boxes revealing letters, live value counter, text entry.
4. Etap geçişi: stage summary, pass/fail.
5. Final: ladder visual (K/2, K, 2K, ×2), bank/continue sheet.
6. Sonuç: final score, share card (image with score, no answers), "Tekrar oyna", submit to leaderboard.
7. Liderlik: daily / weekly / all-time tabs (server); offline shows cached.
8. Ayarlar: nickname, sound, haptics, colour-blind palette, reduce motion respects system, "Hakkında" (licences, privacy policy link).

## Look

Own identity, not Wordle/TV colours. Tokens (dark first, light mode supported):

- background `#0F1220` (light `#F6F4EE`), surface `#1A1F33` (light `#FFFFFF`)
- correct `#2BC4A0` (mint), present `#F2A93B` (saffron), absent `#3A4157` (light `#C9CCD6`)
- accent / brand `#7C6CF2` (iris)
- colour-blind palette: correct `#3D7BF7` blue, present `#F28C28` orange
- Rounded tiles, tactile flip animations, haptic on reveal, short original synthesized sounds.

## Multiplayer readiness

Engine state is per player; a future 3-player mode feeds the same events per player with a shared seed. Nothing in v1 UI depends on a single player beyond the current screen.
