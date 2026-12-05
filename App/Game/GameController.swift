import Foundation
import Observation
import HarfselKit

struct CompletedPuzzle: Sendable {
    let state: RunState
    let puzzle: WordPuzzleState
}

@MainActor
@Observable
final class GameController {
    let id = UUID()
    let bank: WordBank
    let demo: Bool
    private(set) var state: RunState
    private(set) var recorder: RunRecorder
    var input: [Character?] = []
    var typedPositions: Set<Int> = []
    var cursor = 0
    var nowMs = 0
    var message = "İlk harf bizden, kelime senden."
    var invalidTrigger = 0
    var shakingRow: Int?
    var successTrigger = 0
    var largeCelebration = false
    var isNewRecord = false
    var keyTrigger = 0
    var lockRevealTrigger = 0
    var completedPuzzle: CompletedPuzzle?
    var missedAnswer: String?
    var isRevealing = false
    var forfeited = false
    var passedStages: Set<Int> = []
    var reachedFinal = false
    var hasStarted = false
    var wordsSolved = 0
    var continueAtMs: Int?
    @ObservationIgnored let clock = ContinuousClock()
    @ObservationIgnored var origin = ContinuousClock.now
    @ObservationIgnored var backgroundAt: ContinuousClock.Instant?
    @ObservationIgnored var deadlineTask: Task<Void, Never>?
    @ObservationIgnored var lockTask: Task<Void, Never>?
    @ObservationIgnored var pulseTask: Task<Void, Never>?
    @ObservationIgnored var revealTask: Task<Void, Never>?
    @ObservationIgnored var missedTask: Task<Void, Never>?
    @ObservationIgnored var startTask: Task<Void, Never>?
    @ObservationIgnored var continueTask: Task<Void, Never>?
    @ObservationIgnored var lastGuessTimeMs: Int?
    @ObservationIgnored let sounds = SoundPlayer()
    @ObservationIgnored var recordedResult = false
    @ObservationIgnored var onFinish: (@MainActor (GameController) -> Void)?
    @ObservationIgnored var onMilestone: (@MainActor (Set<Int>, Bool) -> Void)?

    init(bank: WordBank, demo: DemoRun? = nil, seed: UInt64? = nil, mode: GameMode = .solo) {
        self.bank = bank
        self.demo = demo != nil
        let seed = demo?.state.seed ?? seed ?? UInt64.random(in: UInt64.min...UInt64.max)
        recorder = demo?.recorder ?? RunRecorder(seed: seed, listsHash: bank.listsHash, mode: mode)
        state = demo?.state ?? RunEngine.reduce(RunEngine.start(seed: seed, bank: bank, mode: mode), .start(t: 0), bank: bank)
        nowMs = demo?.timeMs ?? 0
        wordsSolved = demo?.wordsSolved ?? 0
        hasStarted = demo != nil
        resetInput()
        if state.lastFeedback == .invalidWord { message = "Sözlükte yok · bir hak gitti" }
    }

    var visibleState: RunState { completedPuzzle?.state ?? state }
    var visiblePuzzle: WordPuzzleState? { completedPuzzle?.puzzle ?? state.puzzle }
    var finished: Bool { state.isFinished || forfeited }
    var score: Int { forfeited ? 0 : state.finalScore }
    var log: RunLog { recorder.buildLog(score: score) }
    var isMatch: Bool { state.mode == .match }
    var remainingMs: Int {
        let remaining = max(0, (state.deadlineMs ?? nowMs) - nowMs)
        guard let puzzle = state.puzzle, case .stage = state.phase else { return remaining }
        return min(remaining, puzzle.wordTimeMs)
    }
    var lockedOut: Bool { (state.lock?.lockoutUntilMs ?? 0) > nowMs }
    var acceptsInput: Bool { hasStarted && !demo && !finished && !isRevealing && !lockedOut && backgroundAt == nil && !input.isEmpty }

    func start(origin: ContinuousClock.Instant? = nil) {
        guard !demo else { return }
        self.origin = origin ?? clock.now
        startWhenReady()
    }

    func type(_ text: String) {
        guard acceptsInput else { return }
        for letter in TurkishText.normalize(text) where cursor < input.count {
            if cursor == firstEditable, firstEditable > 0, typedPositions.isEmpty, letter == input[0] { continue }
            input[cursor] = letter
            typedPositions.insert(cursor)
            cursor += 1
        }
        keyTrigger += 1
        sounds.play(.key)
        holdLock()
    }

    private func holdLock() {
        if case .lock = state.phase { send(.lockHold) }
    }

    func delete() {
        guard acceptsInput else { return }
        holdLock()
        if !typedPositions.contains(cursor) {
            cursor = min(input.count - 1, max(firstEditable, cursor - 1))
        }
        keyTrigger += 1
        sounds.play(.key)
        guard cursor >= firstEditable else { return }
        input[cursor] = hintLetters.indices.contains(cursor) ? hintLetters[cursor] : nil
        typedPositions.remove(cursor)
    }

    func select(_ index: Int) {
        guard acceptsInput, input.indices.contains(index), index >= firstEditable else { return }
        cursor = index
    }

    func submit() {
        guard acceptsInput else { return }
        if let lock = state.lock {
            let revealed = lock.revealedLetters
            input = input.enumerated().map { index, letter in letter ?? (revealed.indices.contains(index) ? revealed[index] : nil) }
        }
        guard input.allSatisfy({ $0 != nil }) else {
            message = "Tüm harfleri tamamla."
            shakingRow = state.puzzle?.rows.count
            invalidTrigger += 1
            sounds.play(.wrong)
            return
        }
        let text = TurkishText.normalize(String(input.compactMap { $0 }))
        let time = elapsedMs()
        if let last = lastGuessTimeMs, time - last < 500 { return }
        send(state.lock == nil ? .guess(text) : .lockGuess(text))
    }

    func send(_ kind: RunEvent.Kind) {
        guard hasStarted, !demo, !finished, backgroundAt == nil else { return }
        let time = elapsedMs()
        if let deadline = state.deadlineMs, time >= deadline {
            apply(RunEvent.timeout(t: time))
            return
        }
        apply(RunEvent(t: time, kind: kind))
    }

    func apply(_ event: RunEvent) {
        let old = state
        state = RunEngine.reduce(old, event, bank: bank)
        recorder = recorder.appending(event)
        switch event.kind {
        case .guess, .lockGuess: lastGuessTimeMs = event.t
        default: break
        }
        nowMs = max(nowMs, event.t)
        if case .wordSolved = state.lastFeedback { wordsSolved += 1 }
        if case .lockSolved = state.lastFeedback { wordsSolved += 1 }
        if old.phase != state.phase {
            if isMatch, case .stageResult = state.phase { continueAtMs = event.t + 3000 }
            else { continueAtMs = nil }
        }
        let previousStages = passedStages
        let previouslyReachedFinal = reachedFinal
        if case .stageResult(let stage, true) = state.phase { passedStages.insert(stage) }
        if state.isFinal { reachedFinal = true }
        let newStages = passedStages.subtracting(previousStages)
        if !newStages.isEmpty || reachedFinal != previouslyReachedFinal {
            onMilestone?(newStages, reachedFinal && !previouslyReachedFinal)
        }
        handleFeedback(old: old, event: event)
        if old.puzzle != state.puzzle || old.phase != state.phase { resetInput() }
        else if state.lock != nil {
            for index in input.indices where !typedPositions.contains(index) {
                input[index] = hintLetters[index]
            }
        }
        if old.deadlineMs != state.deadlineMs || old.phase != state.phase { scheduleTimers() }
        finishIfNeeded()
    }

    func resetInput() {
        input = hintLetters
        typedPositions = []
        cursor = firstEditable
    }

    var firstEditable: Int { state.puzzle == nil ? 0 : min(1, max(0, input.count - 1)) }

    var hintLetters: [Character?] { state.puzzle?.hintRow ?? state.lock?.revealedLetters ?? [] }

    func forfeit() {
        guard !demo, !finished else { return }
        forfeited = true
        message = "Oyun yarıda bırakıldı. Bu oyun liderliğe gönderilmez."
        stopTasks()
        completedPuzzle = nil
        isRevealing = false
        sounds.stop()
        finishIfNeeded()
    }

    func finishIfNeeded() {
        guard finished, !recordedResult, !demo else { return }
        recordedResult = true
        stopTimers()
        onFinish?(self)
    }
}
