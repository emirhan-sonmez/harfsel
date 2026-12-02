# Harfsel iOS App (`App/`) Pre-TestFlight Review

Reviewed `App/` against `docs/SPEC.md`, `Packages/HarfselKit`, `project.yml`, `docs/APPSTORE.md`, and the backend contract in `server/harfsel_server/`. All findings below are concrete and verified from source, ordered by severity.

---

## Critical

### 1. Unthrottled / logged invalid guesses trigger server-side `speed` rejection (`MIN_GUESS_GAP_MS = 450`), failing submission of an entire valid run
- **Location:** `App/Game/GameController.swift:91-101, 113-117` (vs. `server/harfsel_server/verify.py:1, 26-31`)
- **Failure scenario:** `GameController.submit()` sends `.guess(text)` directly to `apply(_:)` with no cooldown and without checking `bank.isValidGuess` locally, and `apply(_:)` appends every event—including `.invalidWord` guesses—to `recorder`. Because `.invalidWord` does not trigger `retainGuess` (`App/Game/GameFeedback.swift:8-11`), `isRevealing` stays `false` and `acceptsInput` stays `true`. If a player enters an invalid word and accidentally double-taps Return (on-screen or hardware keyboard) or fixes one letter and taps Return within 450 ms, `recorder.events` contains two `.guess` events with `t2 - t1 < 450`. When the player later finishes a high-scoring run and submits it, `server/harfsel_server/verify.py:29-30` rejects the entire run with HTTP 422 (`"reason": "speed"`), and `LeaderboardStore.retryPending()` (`App/Network/LeaderboardStore.swift:115-117`) deletes the queued run while showing an unrelated "check your nickname" error.
- **Minimal fix:**
  1. In `GameController.submit()`, when `state.lock == nil` and `let puzzle = state.puzzle`, check `bank.isValidGuess(text, length: puzzle.length)` locally before calling `send(.guess(text))`; on invalid words, display `"Sözlükte yok"`, trigger shake/sound/VoiceOver, and do not record a `.guess` event in `recorder` (invalid guesses do not alter puzzle, RNG, or score state).
  2. Track `lastGuessTimeMs: Int?` in `GameController` and require `elapsedMs() - last >= 450` before emitting `.guess` or `.lockGuess` so rapid valid taps (especially once Finding #4 is fixed) can never violate `MIN_GUESS_GAP_MS`.

---

## High

### 2. Client `NicknamePolicy` diverges from server `nickname.py`: bypasses leetspeak profanity filter (Guideline 1.2), falsely blocks benign `"hore"` words, and accepts characters the server rejects with 422 (trapping submission on `ResultScreen`)
- **Location:** `App/Network/NicknamePolicy.swift:17-36`, `App/Resources/nickname-deny.txt:32`, `App/Screens/ResultScreen.swift:49-57` (vs. `server/harfsel_server/nickname.py:4-14, 25-34`)
- **Failure scenario:**
  1. `NicknamePolicy.fold(_:)` calls `TurkishText.normalize(_:)`, which strips all digits `0-9` and ASCII letters `q`, `w`, `x` (`Packages/HarfselKit/Sources/HarfselKit/TurkishText.swift:12-42`). Leetspeak profanity (`"5iktir"`, `"0rospu"`, `"s1kik"`, `"p0rn"`, `"g0tveren"`, `"4dmin"`, `"n4z1"`) passes client validation unchecked (Guideline 1.2 UGC filter gap), then gets rejected by the server (`nickname.py:5`) with HTTP 422.
  2. `App/Resources/nickname-deny.txt:32` contains `"whore"`. Because `fold("whore")` strips `"w"` to `"hore"`, innocent nicknames containing `"hore"` (e.g., `"shore"`, `"chore"`, `"Horeca"`) are falsely blocked on the client.
  3. `NicknamePolicy.error(for:)` allows all `CharacterSet.letters` and `CharacterSet.decimalDigits`, whereas `server/harfsel_server/nickname.py:4` enforces `^[0-9A-Za-zÇĞİÖŞÜçğıöşü _]{3,16}$`. Standard Turkish circumflex names like `"Kâzım"` or `"Âdem"` (or `"Émir"`) pass client validation, save to `@AppStorage("nickname")`, and fail on `POST /v1/runs` with HTTP 422 (`"reason": "nickname"`).
  4. On `ResultScreen.swift:49-51`, tapping "Liderliğe gönder" only opens `NicknameSheet` if `NicknamePolicy().error(for: nickname) != nil`. Because the rejected nickname still passes `NicknamePolicy`, tapping submit again loops into 422 forever with no UI on `ResultScreen` to edit the nickname—forcing the user to leave `ResultScreen` via "Ana sayfa" (which sets `model.game = nil` and permanently loses the run).
- **Minimal fix:**
  1. Align `NicknamePolicy` with `server/harfsel_server/nickname.py`: collapse internal whitespace runs to a single space, restrict allowed scalars to ASCII `0-9A-Za-z`, Turkish `ÇĞİÖŞÜçğıöşü`, `" "`, and `"_"`, and implement `fold(_:)` via Turkish lowercase (`I→ı`, `İ→i`, `.lowercased()`) + diacritic/leetspeak map (`ı→i, ç→c, ğ→g, ö→o, ş→s, ü→u, 0→o, 1→i, 3→e, 4→a, 5→s, 7→t`) keeping ASCII `a-z` (including `q`, `w`, `x`) rather than `TurkishText.normalize`.
  2. On `ResultScreen`, offer a "Takma adı değiştir" action (or open `NicknameSheet`) whenever a submission is rejected for nickname reasons.

### 3. `lockTask` races `deadlineTask` at lock-word expiry and clobbers `.lockFailed(answer)` into `.ignored`, hiding the answer and suppressing fail feedback
- **Location:** `App/Game/GameClock.swift:22-31` (vs. `Packages/HarfselKit/Sources/HarfselKit/RunEngine.swift:58-74` and `App/Game/StageTransitionView.swift:35-37`)
- **Failure scenario:** `lockTask` wakes every 250 ms and calls `self.apply(.lockTick(t: self.elapsedMs()))` directly, bypassing `GameController.send(_:)`'s expired-deadline guard (`App/Game/GameController.swift:106-109`). Lock durations are exact multiples of 1,500 ms (also a multiple of 250 ms), so `lockTask` routinely fires on `@MainActor` at `t >= deadlineMs` before `deadlineTask`. In `RunEngine.reduce`, the `while` loop first applies `applyTimeout` (moving `phase` to `.stageResult(stageIndex, passed)` with `lastFeedback = .lockFailed(answer)`), then falls through to `applyEvent(..., .lockTick)` -> `handleLockTick` sees `phase != .lock` and returns `ignoring(current)`, overwriting `lastFeedback` with `.ignored`. As a result, `GameFeedback.swift:36` skips the fail sound, error haptic, and VoiceOver announcement, and `StageTransitionView.swift:35` (`if case .lockFailed(let answer)`) fails to show the lock word's answer.
- **Minimal fix:** In `App/Game/GameClock.swift:28`, call `self.send(.lockTick)` instead of `self.apply(.lockTick(t: self.elapsedMs()))` so an expired timestamp emits `.timeout(t:)` cleanly.

### 4. `retainGuess` runs on every intermediate `.guessEvaluated` and hides Lock Word transitions for 1.05 s; timeouts during reveal leave stale UI frozen on screen
- **Location:** `App/Game/GameFeedback.swift:18-35, 48-66`, `App/Game/GameScreen.swift:14-20`, `App/Game/GameHeader.swift:23-25, 33-36`
- **Failure scenario:**
  1. `GameFeedback.swift:35` calls `retainGuess` on `.guessEvaluated`, even though the engine did **not** discard or advance the puzzle (`state.puzzle` already contains the evaluated row and merged `hintRow`). Setting `completedPuzzle` and `isRevealing = true` for 1,050 ms disables all input (`acceptsInput == false`) and hides the next row's newly earned hints (`PuzzleGrid.swift:35`) on every single guess while Stage 1/2 speed-bonus, Stage 3 (120 s), Final Ladder (90 s), and Super Word (60 s) clocks keep ticking—burning ~35–40 s of a typical 120 s Stage 3 run.
  2. If `deadlineTask` fires `.timeout` while `isRevealing == true` (any guess submitted with `< 1.05 s` left), `retainGuess` hits `guard case .guess = event.kind` (`GameFeedback.swift:49`) and returns **without cancelling `revealTask` or clearing `completedPuzzle`/`isRevealing`**, leaving the expired puzzle frozen on screen while the next word/phase timer runs underneath.
  3. When Word 5 of Stage 1 or Stage 2 ends via a guess, `RunEngine` immediately enters `.lock(stage)` (`lock.startTimeMs = event.t`) and `scheduleTimers()` starts `lockTask`. Because `GameScreen.swift:16` renders `WordGameView` while `visiblePuzzle != nil`, the player stays stuck on Word 5 for 1.05 s—seeing Word 5's title paired with the Lock Word's 15 s / 16.5 s `TimerRing` (`GameHeader.swift:23-25`)—losing 70% of the first 1.5 s reveal window before `LockWordView` appears.
- **Minimal fix:**
  1. Remove `retainGuess(old: old, event: event)` from `case .guessEvaluated:` in `App/Game/GameFeedback.swift:35` (the new row is already in `state.puzzle.rows` and flips via `LetterTile`'s `.task(id: state)` without locking input).
  2. When `.timeout` arrives, or when transitioning from `.stage` into `.lock`, immediately cancel `revealTask` and clear `completedPuzzle = nil; isRevealing = false`.

### 5. iOS app prewarming before first unlock permanently locks out Keychain `deviceID` and can wipe saved stats / pending queue on next write
- **Location:** `App/Network/LeaderboardStore.swift:19, 27-31`, `App/Persistence/StatsStore.swift:24, 52-59`, `App/Persistence/LocalFiles.swift:19`, `App/Persistence/DeviceIdentity.swift:28`
- **Failure scenario:** Keychain identity uses `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` and all local JSON files use `.completeFileProtectionUntilFirstUserAuthentication`. On iOS 15+, app prewarming after a device reboot can instantiate `AppModel` (and thus `StatsStore.init` and `LeaderboardStore.init`) **before** first unlock, when Keychain returns `errSecInteractionNotAllowed` and protected file reads fail with permission errors:
  1. Because `LeaderboardStore.deviceID` is a `let` constant set once in `init`, it remains `nil` for the entire process lifetime even after the user unlocks and foregrounds the app, permanently breaking leaderboard loading, submission, reporting, and About until force-quit.
  2. `StatsStore.init` (`StatsStore.swift:24`) and `LeaderboardStore.init` (`LeaderboardStore.swift:29-31`) swallow read errors via `try?` and initialize in-memory state to `.empty` / `[]`. When the user unlocks and starts a game, `StatsStore.startRun()` overwrites `stats.json` with `bestScore: 0, runs: 1`, permanently destroying prior statistics and best score (and subsequent writes in `LeaderboardStore` similarly wipe `pending-runs.json`, `submitted-runs.json`, or `blocked-names.json`).
- **Minimal fix:**
  1. Change `deviceID` to `private(set) var` and lazily reload via `DeviceIdentity.load()` on scene `.active` and before `submit`/`report`/`load`.
  2. Distinguish `CocoaError.fileReadNoSuchFile` from unreadable/protected file errors in `LocalFiles.read`; if initial load failed for any reason other than missing file, mark stores as unloaded, retry loading on `.active`, and refuse to overwrite disk files until loaded.

### 6. Concurrent `LeaderboardStore.submit()` during an active `retryPending()` drops the new run from upload and clears its status message on `ResultScreen`
- **Location:** `App/Network/LeaderboardStore.swift:70-123`, `App/Screens/ResultScreen.swift:63-65, 70-72`
- **Failure scenario:** Suppose run `A` is queued offline in `pending`. The user finishes run `B`, taps "Liderliğe gönder", and `NicknameSheet` opens. While the user types a nickname, connectivity returns and `NWPathMonitor` (or `sceneChanged(.active)`) starts `retryPending()`, setting `sending = true` and iterating over the value-copied snapshot `for entry in pending` (`[A]`). The user taps "Kaydet ve puanı gönder" in `NicknameSheet` (which does not check `model.leaderboard.sending`): `submit(B)` appends `B` to `pending`, sets `submissionRunID = B`, and calls `await retryPending()`, which immediately returns on `guard !demo, !sending` (`LeaderboardStore.swift:95`). When `A` finishes, `retryPending()` overwrites `submissionRunID = A` (making `ResultScreen.swift:63`'s `submissionRunID == game.id` false, hiding all status text for `B`) and resets `sending = false`—leaving `B` unsent in `pending` until a later app activation or manual retry.
- **Minimal fix:** Replace the single `for entry in pending` snapshot loop in `retryPending()` with a draining loop (e.g., `var needsRetry = false` set when `retryPending()` is called while `sending == true`, or looping until no unattempted entries remain in `pending`), and store submission status per run `UUID` (or only update `submissionMessage` when `entry.id == submissionRunID`) so background retries of older runs do not hide the active `ResultScreen`'s feedback.

---

## Medium

### 7. `GameController.delete()` erases the cell to the *left* of the cursor instead of the selected cell, making it impossible to delete the last letter after tapping it
- **Location:** `App/Game/GameController.swift:78-89`
- **Failure scenario:** Tapping a tile calls `select(index)` (`0..<input.count`), highlighting that tile with the iris border. Pressing Backspace calls `delete()`, which unconditionally runs `cursor = max(0, cursor - 1); input[min(cursor, input.count - 1)] = nil`. On a row with hints `["k", nil, nil, "e"]` (or after typing `"kale"` and tapping cell 3 to fix `"e"`), tapping cell 3 (`cursor = 3`) and pressing Backspace moves `cursor` to `2` and clears `input[2]` (already `nil`), leaving `input[3] = "e"` untouched. Because `select(_:)` never sets `cursor = input.count`, the user cannot delete the last letter via Backspace without typing across the entire row first. Meanwhile, tapping cell 0 (`cursor = 0`) *does* delete `input[0]`, making Backspace inconsistent.
- **Minimal fix:** In `GameController.delete()`, if `cursor < input.count && input[cursor] != nil`, clear `input[cursor] = nil` (keeping `cursor` at that cell); otherwise decrement `cursor = max(0, cursor - 1)` and clear `input[cursor] = nil`.

### 8. `GET /v1/leaderboard` transmits persistent Keychain `deviceId` before any score submission (contradicting Privacy Policy) and blocks read-only browsing when Keychain is unavailable
- **Location:** `App/Network/LeaderboardStore.swift:46-58`, `App/Network/LeaderboardAPI.swift:66-73` (vs. `server/harfsel_server/pages/gizlilik.html:14-20, 31` and `server/harfsel_server/app.py:118-119`)
- **Failure scenario:** The privacy policy (`gizlilik.html`) states that the random anonymous device ID is sent *"Bir skoru liderlik tablosuna gönderdiğinizde"* / *"If you submit a score to the leaderboard"*. However, opening "Liderlik" on a fresh install—without ever playing or submitting a score—immediately sends `GET /v1/leaderboard?period=day&deviceId=<Keychain-UUID>` (Guideline 5.1 privacy-disclosure mismatch). In addition, `LeaderboardStore.load(_:)` aborts if `deviceID == nil`, even though `server/harfsel_server/app.py:118-119` already treats `deviceId` as optional and returns the public leaderboard without it.
- **Minimal fix:** Make `deviceID: String?` optional in `LeaderboardAPI.leaderboard(period:deviceID:)` (omit the `deviceId` query item when `nil`). In `LeaderboardStore.load(_:)`, only send `deviceID` if `!submittedIDs.isEmpty`, key the cache file with `deviceID ?? "public"`, and allow viewing the leaderboard even when `deviceID == nil`.

### 9. Hardware keyboard Return and non-Turkish letters fire error buzzes, haptics, and key clicks on `StageTransitionView` and filled grids
- **Location:** `App/Game/GameScreen.swift:49-60`, `App/Game/GameController.swift:59, 68-76, 91-98`
- **Failure scenario:** `GameScreen` keeps `.focusable(!game.demo && !game.finished)` active during `.stageResult`, `.finalChoice`, and `.superOffer`, where `input` is `[]` and `acceptsInput` is still `true`. Pressing Return on an iPad hardware keyboard while viewing `StageTransitionView` calls `game.submit()`, fails `guard !input.isEmpty`, sets `message = "Tüm harfleri tamamla."`, fires `invalidTrigger += 1` (error haptic), and plays `.wrong`. Likewise, in `GameController.type(_:)`, pressing `q`, `w`, or `x` on a hardware keyboard (matched by `.letters`, stripped to `""` by `TurkishText.normalize`) or typing past `input.count` still fires `keyTrigger += 1` and plays `.key` without inserting a letter.
- **Minimal fix:**
  1. Guard `!input.isEmpty` in `GameController.acceptsInput` (or before firing `invalidTrigger`/`.wrong` in `submit()`), and optionally map Return on `.stageResult` to `game.send(.continue)`.
  2. In `GameController.type(_:)`, only increment `keyTrigger` and call `sounds.play(.key)` if at least one letter was written to `input`.

---

## Low

### 10. `LeaderboardAPI` throws on HTTP 422 before decoding `SubmissionResponse`, making `accepted == false` dead code and misreporting replay/lists errors as nickname errors
- **Location:** `App/Network/LeaderboardAPI.swift:106-111`, `App/Network/LeaderboardStore.swift:106-117` (vs. `server/harfsel_server/app.py:43-61`)
- **Failure scenario:** The server always returns HTTP 400 or 422 (never HTTP 200) for `{"accepted": false, "reason": ...}`. Because `LeaderboardAPI.data(for:)` throws `APIError.response(422)` before JSON decoding, `LeaderboardStore.swift:111-113` (`if !result.accepted`) is unreachable and every 422—including `"lists"` (outdated word list requiring app update), `"speed"`, or `"replay"`—displays *"Gönderim kabul edilmedi. Takma adını kontrol edip yeniden dene."*, misdirecting the user to change their nickname.
- **Minimal fix:** In `LeaderboardAPI.submit(_:)`, allow decoding `SubmissionResponse` on HTTP 422 (in addition to 2xx) and map `result.reason` in `LeaderboardStore.retryPending()` (`"nickname"` -> nickname message, `"lists"` -> app update message, other reasons -> `"Bu oyun doğrulanamadı..."`).

### 11. `SoundPlayer.play(_:)` reconfigures and activates `AVAudioSession` synchronously on `@MainActor` on every keystroke and timer tick
- **Location:** `App/Audio/SoundPlayer.swift:35-68`
- **Failure scenario:** Every key tap (`.key`) and countdown tick (`.tick`) calls `AVAudioSession.sharedInstance().setCategory(...)` and `setActive(true)` synchronously on `@MainActor`, triggering XPC IPC to `mediaserverd` and reallocating/synthesizing PCM buffers on the main thread, risking typing stutter/dropped frames (especially when background audio is mixing).
- **Minimal fix:** Cache `private var sessionActive = false` (resetting to `false` in `stop()` and `catch`), configure/activate `AVAudioSession` only when `!sessionActive`, and precompute the 9 tiny `AVAudioPCMBuffer` instances once.

### 12. Minor App Review and stage-transition polish
- **Locations:** `App/Screens/LeaderboardScreen.swift:83-93` (vs. `docs/APPSTORE.md:67`), `App/Game/StageTransitionView.swift:35-40`
- **Failure scenarios:**
  1. `docs/APPSTORE.md:67` tells App Review *"Every leaderboard row has a 'Bildir' (Report) button"*, whereas `LeaderboardScreen.swift:83-91` places `"Uygunsuz adı bildir"` and `"Bu adı gizle"` inside an `ellipsis` (`...`) `Menu`. Update the review note wording to reference the `...` row menu so reviewers locate it immediately.
  2. Ending Stage 3 by tapping `"Pas · −5 sn"` with `≤ 5 s` remaining sets `lastFeedback = .wordSkipped(answer)` (`Packages/HarfselKit/Sources/HarfselKit/RunEngineFlow.swift:14-32`), but `StageTransitionView.swift:35-40` only renders `.lockFailed` and `.wordFailed`, omitting the skipped final word's answer.
- **Minimal fix:** Update `docs/APPSTORE.md:67` to describe the `...` menu, and match `case .wordFailed(let answer), .wordSkipped(let answer):` in `App/Game/StageTransitionView.swift:38`.

---

## Verified Clean (No Bugs Found)
- **Array bounds & force unwraps:** All array accesses across `PuzzleGrid`, `LockWordView`, `GameHeader`, `StageTransitionView`, `ResultScreen`, `FinalLadder`, and `GameController` are bounds-safe across 4/5/6/7/9/10/11-letter transitions; the only `!` force unwraps are compile-time constant HTTPS URLs in `App/Screens/AboutScreen.swift:6-7`.
- **Retain cycles & task cancellation:** All `GameController` background tasks (`deadlineTask`, `lockTask`, `pulseTask`, `revealTask`), `AppModel` closures (`onFinish`, `onMilestone`), and `NWPathMonitor` handler use `[weak self]`, and `AppModel.play()` / `AppModel.home()` / `enterBackground()` cancel tasks cleanly.
- **No undeclared network fields / offline launch:** `POST /v1/runs` sends only `{deviceId, nickname, log}` (omitting local `PendingRun.id`); `POST /v1/report` sends only `{deviceId, nickname}`; `URLSessionConfiguration.ephemeral` is used with 10 s timeouts; offline launch makes no blocking network requests and handles missing word banks gracefully.
- **iPad multitasking & Privacy Manifest:** `project.yml:43-48` sets `UIRequiresFullScreen: false` with all four iPad orientations; `WordGameView` and `LockWordView` adapt cleanly to compact/wide widths; `App/Resources/PrivacyInfo.xcprivacy` declares UserDefaults (`CA92.1`), `UserID`, and `GameplayContent` consistent with `docs/APPSTORE.md`.
