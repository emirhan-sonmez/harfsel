# Harfsel UI integration notes

The app uses the integrated HarfselKit public declarations. No engine, word-list, workflow, or project configuration files were changed. The existing director-provided AppIcon asset and nickname deny-list contents were preserved. All app Swift files are under 300 lines and contain no code comments.

## Engine integration

- `GameController` is `@MainActor @Observable`, with an immutable `RunState` replaced through `RunEngine.reduce`. Events use `RunEvent(t:kind:)`; the recorder uses `appending` and `buildLog(score:)`. The initial recorder start event is also reduced exactly once.
- `RunState.puzzle`, `.lock`, `.deadlineMs`, `.lastFeedback`, `.stageScores`, `.kasa`, `.finalLevel`, and `.finalScore` are used directly. Convenience properties live only in `App/Engine+UI.swift`.
- The engine advances immediately after a solved or exhausted word and does not retain its last guess. The app preserves a presentation-only `CompletedPuzzle` for 1.05 seconds, using `GuessRow` and `Evaluator.evaluate` for the submitted row. Engine deadlines continue during this reveal. It never writes presentation data back into engine state.
- Input starts with the engine hint row. Typing starts at position zero, so a full word may overwrite every hint. Tapping a cell selects it. Hardware letters pass through `TurkishText.normalize`; Return submits and Delete removes a letter. Command/control shortcuts are not consumed as letters.
- A late user action first records an expired timeout and discards that stale action, avoiding applying the previous puzzle's draft to a newly dealt puzzle. Deadline tasks sleep until the absolute `ContinuousClock` instant. The reducer catches up late deadlines. Lock ticks run every 250 ms; display updates run every 100 ms.
- Final decisions follow the engine's paused ladder timer. A regular choice uses `bank` / `continue`; the super offer uses `superDecline` / `superAccept`.
- The engine has no forfeit event or finish reason. After at least 30 seconds in the background, the controller marks the run locally forfeited, scores it as zero, cancels its tasks, and prohibits leaderboard submission. No invented event or modified engine state is sent to the server. Returning sooner preserves elapsed time and catches up deadlines/reveals. Process termination abandons the active run; it is not restored.
- Runs are counted when started. Stage passes and reaching the final are saved at their milestones, and best scores on completion. This preserves milestones when a process is terminated later.
- Bundled-bank loading errors and missing required answer/lock pools produce the friendly Home error “Kelime listeleri yüklenemedi”. No live game starts until the bank supports every standard phase.

## Network and persistence

- The API base is the HTTPS `HarfselAPIBase` Info.plist value. Requests use an ephemeral URLSession with 10-second request/resource timeouts. Request bodies match the specified service contract; the local pending-run UUID is not added to the POST body.
- The anonymous UUID is stored in a nonsynchronizing Keychain item with `AfterFirstUnlockThisDeviceOnly` accessibility. If unavailable, submissions are blocked instead of inventing a replacement identity. Hakkında displays that same UUID with an explicit copy button.
- Pending logs are written atomically to Application Support before transport. Accepted receipts prevent local duplicate submissions. Connectivity recovery, app activation, launch, and the Settings retry button trigger retries. Transient errors retain the queue; definitive 4xx responses other than 408/429 and `accepted: false` remove rejected entries and show a Turkish message. The pending queue is capped at 100 without silently evicting older entries.
- The server must make retries of an identical device/run log idempotent: a transport timeout can occur after server acceptance. No extra idempotency field was assumed beyond the supplied API.
- Each period has a disk cache scoped to the device identity; offline views identify cached data. Reporting requires an explicit row action and confirmation, POSTs the original nickname, then hides it on success. A separate local hide action works offline; Settings can clear hidden names.
- Nicknames are validated before saving/submitting: 3–16 grapheme characters, Unicode letters/digits, ASCII spaces and underscores, with at least one alphanumeric character. The existing `nickname-deny.txt` is loaded from the bundle. Matching uses Turkish normalization plus Turkish diacritic folding and substring checks. A missing filter resource fails closed for submission.
- UserDefaults stores settings; Codable files in Application Support store statistics, cached lists, pending logs, submission receipts, and hidden names. Writes use atomic file replacement and file protection. No external analytics or tracking SDK is included.
- `PrivacyInfo.xcprivacy` declares app-owned UserDefaults access and functionality-related device identifiers, names, and user content. The stable device identifier links submissions, so the manifest marks these as linked. Release App Store privacy answers must match the final server behavior.
- Word attribution intentionally uses the requested placeholder: “Kelime listeleri açık kaynak sözlüklerden derlenmiştir.” Replace it with final licensed-source details when `docs/WORDS.md` is ready.

## Presentation and demos

- Dark/light and colour-blind palettes use the specification tokens. Colour-blind tiles and keys include distinct symbols. Grid letters have fixed proportional sizes; surrounding copy and scores support Dynamic Type. VoiceOver has Turkish tile states and feedback announcements. Reduce Motion disables tile flips, shake offsets, and score transitions.
- The keyboard stays available below scrolling portrait/compact game content. Wide iPad layouts place the grid beside the keyboard. Long lock words wrap into readable groups of six on narrow layouts.
- Sounds are synthesized into short PCM buffers at runtime with AVAudioEngine. The ambient audio session respects the silent switch. Sound/haptics toggles are independent.
- The share image is rendered with ImageRenderer and shared using ShareLink. Its only run-derived input is the final score. It has no answer, seed, event log, nickname, or device identifier.
- `-demo -screen <name>` supports `home`, `howto`, `stage1`, `stage1-hints`, `lock`, `stage2`, `transition`, `stage3`, `final`, `final-choice`, `result`, `leaderboard`, `settings`, and `about`. An additional `super` name shows the super offer.
- Demo gameplay is scripted with valid events against a small in-memory bank and reconstructed by RunReplayer. It never depends on bundle word lists. Demo controllers do not start clocks, play sounds, mutate stats, or submit; leaderboard entries, identity, and stats are canned. Demo final choices remain frozen.
- Existing `project.yml` recursively includes App sources/resources, so no project change was needed. Keep `nickname-deny.txt` and `PrivacyInfo.xcprivacy` in the generated app's Copy Bundle Resources phase.

## Verification performed

- Re-read all app sources for API names, indexing, lifecycle behavior, Swift concurrency isolation, and iOS 17 compatibility.
- Ran Swift 6 frontend parsing over every app Swift file successfully.
- The repository script identified a Linux Swift 6.4.3 executable outside PATH. Built the unchanged real engine sources into an isolated temporary module, supplying only a temporary `Bundle.module` shim because SwiftPM was not invoked.
- Compiled the actual controller, clock, demo, nickname, and engine-helper sources with Swift language mode 6 and strict concurrency. Audio and the single UIKit accessibility announcement were replaced by temporary no-op platform shims for this Linux-only harness.
- Executed 283 assertions covering demo word lengths/alphabet, all scripted phases, deterministic replay equality, frozen demos, carried hints, invalid guesses, input submission, retained solved rows, early/exact/late deadlines, background cancellation/resumption/forfeiture, lock reveal/lockout, nickname limits, and every deny-list entry in lowercase and Turkish uppercase. All passed.
- Strict-concurrency type-checking also passed for the app model, persistence and networking layers with temporary Linux platform shims (FoundationNetworking import, omission of Darwin-only `waitsForConnectivity`, and Keychain/reachability/ScenePhase stand-ins). This checks portable logic, not the Apple framework implementations.
- Validated resource JSON/plist structure, the 29-letter keyboard, source length/comment rules, and whitespace. Temporary build/test artifacts were removed.

## Remaining platform verification

There is no Xcode, Apple SDK, or iOS simulator here. SwiftUI, UIKit, Security, Network and AVFoundation integration still require the macOS CI build and simulator/device checks. Run every screenshot route on the 6.9-inch iPhone and 13-inch iPad, including light/dark mode, large Dynamic Type, Reduce Motion, VoiceOver, hardware keyboard focus, silent switch, background expiry, Keychain reinstall behavior, offline queue retries, report handling, and share rendering. No network request was made from this workspace. Real word lists and final licence attribution remain release prerequisites owned by the other workers.
