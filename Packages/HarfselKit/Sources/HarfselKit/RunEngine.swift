public enum RunEngine {
    public static func start(
        seed: UInt64,
        bank: WordBank,
        config: GameConfig = .standard,
        mode: GameMode = .solo
    ) -> RunState {
        var rng = SeededRandom(seed: seed)
        let pool = bank.answers(length: config.stage1WordLength)
        let word = pickWord(from: pool, usedWords: [], rng: &rng)
        let wordTimeMs = config.stage1WordTimeMs
        let puzzle = WordPuzzleState(
            answer: word,
            attemptsLeft: config.maxAttempts,
            wordStartMs: 0,
            wordTimeMs: wordTimeMs,
            wordDeadlineMs: wordTimeMs
        )
        return RunState(
            phase: .stage(1),
            seed: seed,
            rng: rng,
            wordIndex: 0,
            puzzle: puzzle,
            lock: nil,
            stageScores: [0, 0, 0],
            kasa: 0,
            finalLevel: 0,
            finalScore: 0,
            usedWords: [word],
            deadlineMs: wordTimeMs,
            finalLadderRemainingMs: config.finalLadderTimeMs,
            lastEventTimeMs: 0,
            acceptedEvents: 0,
            lastFeedback: .none,
            mode: mode
        )
    }

    public static func reduce(
        _ state: RunState,
        _ event: RunEvent,
        bank: WordBank,
        config: GameConfig = .standard
    ) -> RunState {
        guard event.t >= state.lastEventTimeMs else {
            return ignoring(state)
        }

        if case .start = event.kind {
            return handleStart(state, at: event.t)
        }

        if case .finished = state.phase {
            return ignoring(state)
        }

        var current = state
        var appliedTimeout = false
        while let deadline = current.deadlineMs, event.t >= deadline {
            current = applyTimeout(current, at: deadline, bank: bank, config: config)
            appliedTimeout = true
        }

        if case .timeout = event.kind {
            guard appliedTimeout else {
                return ignoring(state)
            }
            return updatingTimestamp(current, to: event.t)
        }

        if case .finished = current.phase {
            return updatingTimestamp(current, to: event.t)
        }

        return applyEvent(current, event, bank: bank, config: config)
    }

    static func handleStart(_ state: RunState, at t: Int) -> RunState {
        guard state.acceptedEvents == 0,
              case .stage(1) = state.phase,
              let puzzle = state.puzzle else {
            return ignoring(state)
        }
        let deadline = t + puzzle.wordTimeMs
        let reanchored = WordPuzzleState(
            answer: puzzle.answer,
            rows: puzzle.rows,
            hintRow: puzzle.hintRow,
            attemptsLeft: puzzle.attemptsLeft,
            wordStartMs: t,
            wordTimeMs: puzzle.wordTimeMs,
            wordDeadlineMs: deadline
        )
        return RunState(
            phase: state.phase,
            seed: state.seed,
            rng: state.rng,
            wordIndex: state.wordIndex,
            puzzle: reanchored,
            lock: nil,
            stageScores: state.stageScores,
            kasa: state.kasa,
            finalLevel: state.finalLevel,
            finalScore: state.finalScore,
            usedWords: state.usedWords,
            deadlineMs: deadline,
            finalLadderRemainingMs: state.finalLadderRemainingMs,
            lastEventTimeMs: t,
            acceptedEvents: 1,
            lastFeedback: .none,
            mode: state.mode
        )
    }

    static func ignoring(_ state: RunState) -> RunState {
        RunState(
            phase: state.phase,
            seed: state.seed,
            rng: state.rng,
            wordIndex: state.wordIndex,
            puzzle: state.puzzle,
            lock: state.lock,
            stageScores: state.stageScores,
            kasa: state.kasa,
            finalLevel: state.finalLevel,
            finalScore: state.finalScore,
            usedWords: state.usedWords,
            deadlineMs: state.deadlineMs,
            finalLadderRemainingMs: state.finalLadderRemainingMs,
            lastEventTimeMs: state.lastEventTimeMs,
            acceptedEvents: state.acceptedEvents,
            lastFeedback: .ignored,
            mode: state.mode
        )
    }

    static func updatingTimestamp(_ state: RunState, to t: Int) -> RunState {
        RunState(
            phase: state.phase,
            seed: state.seed,
            rng: state.rng,
            wordIndex: state.wordIndex,
            puzzle: state.puzzle,
            lock: state.lock,
            stageScores: state.stageScores,
            kasa: state.kasa,
            finalLevel: state.finalLevel,
            finalScore: state.finalScore,
            usedWords: state.usedWords,
            deadlineMs: state.deadlineMs,
            finalLadderRemainingMs: state.finalLadderRemainingMs,
            lastEventTimeMs: max(state.lastEventTimeMs, t),
            acceptedEvents: state.acceptedEvents,
            lastFeedback: state.lastFeedback,
            mode: state.mode
        )
    }

    static func pickWord(
        from pool: [String],
        usedWords: [String],
        rng: inout SeededRandom
    ) -> String {
        precondition(!pool.isEmpty)
        let usedSet = Set(usedWords)
        if pool.allSatisfy({ usedSet.contains($0) }) {
            return pool[rng.pick(count: pool.count)]
        }
        while true {
            let candidate = pool[rng.pick(count: pool.count)]
            if !usedSet.contains(candidate) {
                return candidate
            }
        }
    }

    static func makeLockRevealOrder(length: Int, rng: inout SeededRandom) -> [Int] {
        guard length > 1 else {
            return length == 1 ? [0] : []
        }
        var order = rng.permutation(length)
        while order[0] == 0 {
            order = rng.permutation(length)
        }
        return order
    }
}
