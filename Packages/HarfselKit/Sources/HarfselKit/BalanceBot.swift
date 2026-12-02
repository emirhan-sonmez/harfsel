public struct BalanceBotConfig: Sendable, Equatable {
    public let baseThinkTimeMs: Int
    public let skill: Double
    public let riskTolerance: Double

    public init(
        baseThinkTimeMs: Int = 5_500,
        skill: Double = 0.55,
        riskTolerance: Double = 0.55
    ) {
        self.baseThinkTimeMs = baseThinkTimeMs
        self.skill = max(0.0, min(1.0, skill))
        self.riskTolerance = max(0.0, min(1.0, riskTolerance))
    }
}

public struct BalanceBotResult: Sendable, Equatable {
    public let finalState: RunState
    public let log: RunLog
    public let passedStage1: Bool
    public let passedStage2: Bool
}

public enum BalanceBot {
    public static func playRun(
        seed: UInt64,
        botSeed: UInt64,
        bank: WordBank,
        config: GameConfig = .standard,
        botConfig: BalanceBotConfig = BalanceBotConfig(),
        mode: GameMode = .solo
    ) -> BalanceBotResult {
        var botRng = SeededRandom(seed: botSeed)
        var state = RunEngine.start(seed: seed, bank: bank, config: config, mode: mode)
        var recorder = RunRecorder(seed: seed, listsHash: bank.listsHash, startTimeMs: 0, mode: mode)
        state = RunEngine.reduce(state, .start(t: 0), bank: bank, config: config)

        var now = 0
        var passedStage1 = false
        var passedStage2 = false
        var guardSteps = 0

        while guardSteps < 2_000 {
            guardSteps += 1
            switch state.phase {
            case .finished:
                let log = recorder.buildLog(score: state.finalScore)
                return BalanceBotResult(
                    finalState: state,
                    log: log,
                    passedStage1: passedStage1,
                    passedStage2: passedStage2
                )

            case .stageResult(let index, let passed):
                if index == 1 { passedStage1 = passed }
                if index == 2 { passedStage2 = passed }
                now = max(now, state.lastEventTimeMs) + 500
                let event = RunEvent.continue(t: now)
                recorder = recorder.appending(event)
                state = RunEngine.reduce(state, event, bank: bank, config: config)

            case .stage, .stage3, .finalLadder, .superWord:
                guard let puzzle = state.puzzle else { break }
                let event = nextWordEvent(
                    state: state,
                    puzzle: puzzle,
                    now: now,
                    bank: bank,
                    botConfig: botConfig,
                    botRng: &botRng
                )
                now = event.t
                recorder = recorder.appending(event)
                state = RunEngine.reduce(state, event, bank: bank, config: config)

            case .lock:
                guard let lock = state.lock else { break }
                let event = nextLockEvent(
                    state: state,
                    lock: lock,
                    now: now,
                    config: config,
                    botConfig: botConfig,
                    botRng: &botRng
                )
                now = event.t
                recorder = recorder.appending(event)
                state = RunEngine.reduce(state, event, bank: bank, config: config)

            case .finalChoice(let step):
                now = max(now, state.lastEventTimeMs) + 1_000
                let factor = step == 0 ? 1.15 : 0.85
                let shouldContinue = state.finalLadderRemainingMs > 18_000
                    && randomUnit(&botRng) < botConfig.riskTolerance * factor
                let event = shouldContinue ? RunEvent.continue(t: now) : RunEvent.bank(t: now)
                recorder = recorder.appending(event)
                state = RunEngine.reduce(state, event, bank: bank, config: config)

            case .superOffer:
                now = max(now, state.lastEventTimeMs) + 1_000
                let accept = randomUnit(&botRng) < botConfig.riskTolerance * 0.70
                let event = accept ? RunEvent.superAccept(t: now) : RunEvent.superDecline(t: now)
                recorder = recorder.appending(event)
                state = RunEngine.reduce(state, event, bank: bank, config: config)
            }
        }

        let log = recorder.buildLog(score: state.finalScore)
        return BalanceBotResult(
            finalState: state,
            log: log,
            passedStage1: passedStage1,
            passedStage2: passedStage2
        )
    }

    public static func consistentCandidates(
        from words: [String],
        puzzle: WordPuzzleState
    ) -> [String] {
        words.filter { candidate in
            guard candidate.count == puzzle.length,
                  candidate.first == puzzle.firstLetter else {
                return false
            }
            for row in puzzle.rows {
                if row.states.contains(.invalid) { continue }
                if Evaluator.evaluate(guess: row.word, answer: candidate) != row.states {
                    return false
                }
            }
            return true
        }
    }

    private static func nextWordEvent(
        state: RunState,
        puzzle: WordPuzzleState,
        now: Int,
        bank: WordBank,
        botConfig: BalanceBotConfig,
        botRng: inout SeededRandom
    ) -> RunEvent {
        let baseNow = max(now, state.lastEventTimeMs)
        let speedScale = 1.65 - 0.95 * botConfig.skill
        let jitter = 0.65 + 0.70 * randomUnit(&botRng)
        let thinkMs = max(700, Int(Double(botConfig.baseThinkTimeMs) * speedScale * jitter))
        let candidateT = max(baseNow, puzzle.wordStartMs) + thinkMs

        if let deadline = state.deadlineMs, candidateT >= deadline {
            return RunEvent.timeout(t: deadline)
        }

        let allWords = bank.answers(length: puzzle.length)
        let consistent = consistentCandidates(from: allWords, puzzle: puzzle)

        if case .stage3 = state.phase,
           puzzle.rows.count >= 2,
           consistent.count > 4,
           randomUnit(&botRng) > botConfig.skill {
            return RunEvent.skip(t: candidateT)
        }

        let guess: String
        if !consistent.isEmpty && randomUnit(&botRng) < botConfig.skill {
            guess = consistent[botRng.pick(count: consistent.count)]
        } else {
            let guessed = Set(puzzle.rows.map(\.word))
            let sameFirst = allWords.filter {
                $0.first == puzzle.firstLetter && !guessed.contains($0)
            }
            if !sameFirst.isEmpty {
                guess = sameFirst[botRng.pick(count: sameFirst.count)]
            } else if !consistent.isEmpty {
                guess = consistent[botRng.pick(count: consistent.count)]
            } else {
                guess = allWords[botRng.pick(count: allWords.count)]
            }
        }
        return RunEvent.guess(t: candidateT, guess)
    }

    private static func nextLockEvent(
        state: RunState,
        lock: LockWordState,
        now: Int,
        config: GameConfig,
        botConfig: BalanceBotConfig,
        botRng: inout SeededRandom
    ) -> RunEvent {
        let deadline = state.deadlineMs ?? (lock.startTimeMs + lock.length * config.lockRevealIntervalMs)
        let baseNow = max(now, state.lastEventTimeMs)
        let rawThreshold = 0.85 - 0.55 * botConfig.skill + (randomUnit(&botRng) - 0.5) * 0.25
        let clampedThreshold = max(0.15, min(1.0, rawThreshold))
        let neededReveals = Int((Double(lock.length) * clampedThreshold).rounded(.up))

        if neededReveals >= lock.length {
            return RunEvent.timeout(t: deadline)
        }

        let minTime = max(baseNow + 400, lock.lockoutUntilMs ?? 0)
        let revealTime = lock.startTimeMs
            + neededReveals * config.lockRevealIntervalMs
            + Int(randomUnit(&botRng) * 1_100)
        let guessT = max(minTime, revealTime)

        if guessT >= deadline {
            return RunEvent.timeout(t: deadline)
        }
        return RunEvent.lockGuess(t: guessT, lock.answer)
    }

    private static func randomUnit(_ rng: inout SeededRandom) -> Double {
        Double(rng.next() >> 11) / Double(UInt64(1) << 53)
    }
}
