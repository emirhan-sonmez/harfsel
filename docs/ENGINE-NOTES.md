# HarfselKit Engine Notes

This document records implementation choices for any areas left open in `docs/SPEC.md` (so the iOS UI and Python server port stay bit-for-bit identical), the golden vector contract, and the `BalanceSim` simulation results with threshold recommendations.

## Deterministic Rules & Spec Clarifications

### 1. Text Normalization & Display (`TurkishText`)
- `normalize(_:)` maps via a fixed lookup table with no `Locale` APIs:
  - Turkish uppercase/lowercase: `I → ı`, `İ → i`, `A–Z → a–z`, `Ç → ç`, `Ğ → ğ`, `Ö → ö`, `Ş → ş`, `Ü → ü`.
  - Circumflex folding: `â/Â → a`, `î/Î → i`, `û/Û → u`.
  - Canonically equivalent combining forms (e.g., `I\u{0307}` and `i\u{0307}`) normalize to `i`; all characters outside the 29-letter alphabet are stripped.
- `display(_:)` uppercases Turkish letters (`i → İ`, `ı → I`, etc.) and leaves non-letter characters untouched.
- `isWord(_:)` returns `true` only for non-empty strings whose Unicode scalars are all NFC lowercase members of the 29-letter alphabet.

### 2. RNG, Word Picking, and Lock Reveal Order (`SeededRandom`)
- `SeededRandom` implements standard SplitMix64:
  - `state = (state + 0x9E3779B97F4A7C15) mod 2^64`
  - `z = state; z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) * 0x94D049BB133111EB; return z ^ (z >> 31)` (all 64-bit unsigned wrapping arithmetic).
- `pick(count:)` returns `Int(next() % UInt64(count))`.
- `permutation(n)` uses top-down Fisher-Yates on `[0, 1, ..., n-1]`: for `i` from `n - 1` down to `1`, `j = Int(next() % UInt64(i + 1))`, swap `result[i]` and `result[j]`.
- **Word picking**: `pickWord` draws from `pool` via `rng.pick(count: pool.count)` and re-draws while the word is already in `usedWords`. If every word in `pool` has already been used (possible only in tiny test fixtures), it falls back to a single draw without looping.
- **Lock word pool**: Lock 1 concatenates `lock(9) + lock(10)` in ascending length order; Lock 2 concatenates `lock(10) + lock(11)` in ascending length order.
- **Lock reveal order**: `makeLockRevealOrder(length:)` repeatedly calls `rng.permutation(length)` until `order[0] != 0` (uniform over all permutations where position 0 is not revealed first).

### 3. Word Bank Hashing (`WordBank`)
- `listsHash` is the first 12 lowercase hex characters of SHA-256 over the raw UTF-8 bytes of all `.txt` files concatenated in ASCII/UTF-8 sorted filename order (`answer-4.txt`, `answer-5.txt`, ..., `lock-10.txt`, `lock-11.txt`, `lock-9.txt`, `valid-4.txt`, ...).
- For in-memory `WordBank(lists:)`, each list is serialized as `words.joined(separator: "\n") + "\n"` (empty string if the list is empty) in sorted filename order so `WordBank(lists:)` and `WordBank.load(fromDirectory:)` produce identical hashes.
- `WordBank.bundled()` throws `WordBankError.noWordListsFound` when `Resources/words` contains no `.txt` files.

### 4. Scoring & Rounding (`Scoring`)
- All integer rounding uses exact integer round-half-up: `(numerator * 2 + denominator) / (denominator * 2)`.
- **Attempt bonus and speed bonus**: Rounded separately to integers (`attemptBonus = roundHalfUp(base * percent, 100)`, `speedBonus = roundHalfUp(40 * base * clampedRemainingMs, 100 * wordTimeMs)`), keeping Stage 1–2 word score strictly equal to `stage3Score + speedBonus`.
  - For 5-letter words (base 150), attempt bonuses are: attempt 1 = 90, attempt 2 = 68 (from 67.5), attempt 3 = 45, attempt 4 = 23 (from 22.5), attempt 5 = 0.
- **Elimination final score**: Being eliminated in Stage 1 or Stage 2 sets `finalScore = kasa` when `eliminatedKeepsKasa` (rule v3), otherwise `0` (v1, v2); `kasa = stageScores[0] + stageScores[1] + stageScores[2]` in both cases.
- **Lock hold clock**: `LockWordState` carries `clockMs` (effective reveal clock, starts at `-lockClueMs`), `syncMs` (event time the clock was last advanced to), `holdUntilMs` and `pausedMs` (paused time counted against `lockHoldCapMs`). The deadline is `max(syncMs, holdUntilMs) + length * lockRevealIntervalMs - clockMs` and is recomputed after every lock event.
- **Final ladder fail score**: Failing step 0 gives `roundHalfUp(kasa, 4)`; failing step 1 gives `roundHalfUp(finalLevelScore(kasa, 1), 2)`; failing step 2 gives `roundHalfUp(finalLevelScore(kasa, 2), 2)`.

### 5. Event Timestamps, Timeouts, and Phase Transitions (`RunEngine`)
- **Start event**: `RunEngine.start(seed:bank:config:)` initializes the run in `.stage(1)` word 0 anchored at `t = 0`. A leading `.start(t:)` event (when `acceptedEvents == 0`) is accepted idempotently (re-anchoring word 0's deadline to `t + stage1WordTimeMs` if `t > 0`); any subsequent `.start` event is ignored.
- **Monotonicity**: Events with `t < lastEventTimeMs` are ignored (`lastFeedback = .ignored`, `lastEventTimeMs` unchanged).
- **Deadline expiry**: Deadlines expire at `t >= deadlineMs`. Before handling any event, `RunEngine.reduce` loops while `deadlineMs != nil && event.t >= deadlineMs!`, applying each expired timeout at exact `at = deadlineMs!` (so replay does not depend on whether or when the UI emitted explicit `.timeout` events).
- **Explicit `.timeout`**: Honoured only if at least one deadline expired; otherwise ignored.
- **Stage word progression**: Solving or failing a word in Stages 1–2 immediately advances to the next word (or to `.lock(stage)` after the 5th word), setting `lastFeedback` (`.wordSolved(points)` / `.wordFailed(answer)`) for UI animation.
- **Stage 3 transition**: When Stage 3's 120 s global timer ends (or a `.skip` 5 s penalty drops `deadlineMs <= t`), the run enters `.stageResult(3, true)` with `deadlineMs = nil`. Sending `.continue` starts `.finalLadder(0)` with its 90 s timer anchored at that `t`.
- **Final ladder timer pause**: The 90 s shared ladder timer pauses during `.finalChoice(step)` (remaining time is stored in `finalLadderRemainingMs` and `deadlineMs` is `nil`) and resumes on `.continue`.
- **Invalid word guesses**: In all word-puzzle phases (`.stage`, `.stage3`, `.finalLadder`, `.superWord`), wrong-length normalized guesses are ignored (`.ignored`, no attempt consumed). Full-length guesses not in the valid list append a `GuessRow` with all `LetterState.invalid`, consume an attempt, leave `hintRow` and `Evaluator.keyboardStates` unchanged, and count toward attempt-based scoring. Feedback is `.invalidWord` unless it was the final attempt, in which case normal word-exhaustion rules apply with `.wordFailed(answer)`.
- **Lock word**:
  - Entering a lock word at `t` sets `startTimeMs = t + lockClueMs` (default `3000` ms). During the clue phase (`t < startTimeMs`), `revealedCount = 0`, value stays at `maxValue`, and guesses are allowed.
  - `revealedCount = min(length, max(0, t - startTimeMs) / 1500)`.
  - Deadline is `startTimeMs + length * 1500`; at `t >= deadline`, the lock word ends with 0 points.
  - Lock guesses are normalized with `TurkishText.normalize(_:)` and checked for exact length before comparison. Wrong-length guesses return `.invalidWord` without triggering lockout. Full-length wrong guesses set `lockoutUntilMs = t + 2000` and return `.wrongLock`. Guesses while `t < lockoutUntilMs` return `.lockLockedOut`.
- **Hint row**: Initialized with `[firstLetter, nil, ...]` and cumulatively merged with every `.correct` position from subsequent guesses, preserving known letters even if the player overwrote them in a later guess.

## Golden Vectors (`docs/vectors/`)

Three golden test vectors are stored in `docs/vectors/`:
- `run-pass.json` (seed `1001`): passes Stages 1 & 2 (with lock words), plays Stage 3 (with skip + timer expiry), solves 4- and 5-letter ladder words, banks at step 1 (`finished:banked:1`, `kasa = 3394`, `finalScore = 3394`).
- `run-elim.json` (seed `2002`): exercises invalid word attempt cost, attempt exhaustion, word timeouts, clue-phase wrong lock guess + lockout, lock timeout, eliminated at Stage 1 (`finished:eliminated:1`, `kasa = 180`, `finalScore = 0`).
- `run-final-super.json` (seed `3003`): clears all stages, solves all 3 ladder words, accepts and solves the 7-letter super word (`finished:superWon`, `kasa = 3775`, `finalScore = 15100`).

Each file has `{ "bank": { "<filename>": [...] }, "log": <RunLog>, "expect": { "phase": "...", "kasa": ..., "finalScore": ..., "stageScores": [s1, s2, s3] } }`.
`GoldenVectorTests` verifies them on normal `./scripts/swift-test.sh` runs and regenerates them only when `HARFSEL_WRITE_VECTORS=1` is set.

## Balance Simulation (`BalanceSim`, N = 2000)

Simulated using `BalanceSim --runs 2000` against the deterministic synthetic Turkish-alphabet fixture bank (`0c516880dfaa`: 600 words each for 4 & 5 letters, 300 for 6, 200 for 7, 120 each for lock 9/10/11) with default `GameConfig.standard` (`stage1Threshold = 600`, `stage2Threshold = 900`):

### Summary Results

| Profile (N = 2000) | S1 Pass Rate | S1 Avg | S2 Pass (Overall) | S2 Pass (of S1) | S2 Avg | S3 Avg (Reachers) | Avg Kasa | Final Score (Avg / p50 / p75 / p90) |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| Average (`skill=0.55`, `think=5500ms`) | 71.2% | 684.1 | 66.1% | 92.9% | 1207.9 | 614.1 | 1950.4 | 1657.9 / 721 / 2364 / 4932 |
| Mixed (`skill=0.25..0.85`, `think=3500..8000ms`) | 63.5% | 659.0 | 58.4% | 91.9% | 1260.6 | 784.9 | 1918.5 | 1758.4 / 694 / 2025 / 5382 |

### Threshold Sweep (Average Player, N = 2000)

| Stage 1 Threshold | Pass Rate | Stage 2 Threshold | Conditional Pass Rate (of S1) |
|---:|---:|---:|---:|
| 450 | 93.7% | 850 | 96.2% |
| 500 | 90.1% | 900 | 92.9% |
| 525 | 86.8% | 950 | 90.4% |
| 550 | 81.8% | 1000 | 87.1% |
| 600 (default) | 71.2% | 1050 | 81.7% |
| 650 | 61.5% | 1100 | 73.5% |
| 700 | 47.9% | 1150 | 64.2% |
| — | — | 1200 | 56.5% |

### Threshold Recommendation (`GameConfig.standard` left unchanged)
- **Stage 1**: Default `600` yields 71.2% for the average bot (tighter than the ~85% target). Lowering `stage1Threshold` to **`530–540`** (e.g. **`525`** or **`540`**) hits ~84–87%.
- **Stage 2**: Default `900` is noticeably looser than Stage 1 (92.9% conditional pass rate) because 5-letter words have higher base points (150), a longer per-word timer (60 s), a larger lock max value (450), and more letter feedback per guess.
  - To target **~65% overall** runs passing Stage 2 (~76% conditional on 85% passing Stage 1): raise `stage2Threshold` to **`1075–1100`**.
  - To target **~65% conditional** pass rate among Stage 1 passers: raise `stage2Threshold` to **`1150`**.
- **Caveat**: Re-run `BalanceSim` once real Turkish word lists are placed in `Packages/HarfselKit/Sources/HarfselKit/Resources/words/` (`BalanceSim` automatically uses `WordBank.bundled()` when `.txt` files are present), as real Turkish word-frequency clustering and larger candidate pools per starting letter will shift empirical pass rates.
