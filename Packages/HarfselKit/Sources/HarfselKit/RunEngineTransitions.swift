extension RunEngine {
    static func applyTimeout(
        _ state: RunState,
        at t: Int,
        bank: WordBank,
        config: GameConfig
    ) -> RunState {
        switch state.phase {
        case .stage(let stageIndex):
            let answer = state.puzzle?.answer ?? ""
            return advanceAfterStageWord(
                state,
                stage: stageIndex,
                points: 0,
                feedback: .wordFailed(answer),
                at: t,
                bank: bank,
                config: config
            )
        case .lock(let stageIndex):
            let answer = state.lock?.answer ?? ""
            let passed = state.mode == .match || state.stageScores[stageIndex - 1] >= config.stageThreshold(stage: stageIndex)
            return RunState(
                phase: .stageResult(stageIndex, passed),
                seed: state.seed,
                rng: state.rng,
                wordIndex: state.wordIndex,
                puzzle: nil,
                lock: nil,
                stageScores: state.stageScores,
                kasa: state.kasa,
                finalLevel: state.finalLevel,
                finalScore: state.finalScore,
                usedWords: state.usedWords,
                deadlineMs: nil,
                finalLadderRemainingMs: state.finalLadderRemainingMs,
                lastEventTimeMs: t,
                acceptedEvents: state.acceptedEvents + 1,
                lastFeedback: .lockFailed(answer),
                mode: state.mode
            )
        case .stage3:
            let answer = state.puzzle?.answer ?? ""
            return RunState(
                phase: .stageResult(3, true),
                seed: state.seed,
                rng: state.rng,
                wordIndex: state.wordIndex,
                puzzle: nil,
                lock: nil,
                stageScores: state.stageScores,
                kasa: state.kasa,
                finalLevel: state.finalLevel,
                finalScore: state.finalScore,
                usedWords: state.usedWords,
                deadlineMs: nil,
                finalLadderRemainingMs: state.finalLadderRemainingMs,
                lastEventTimeMs: t,
                acceptedEvents: state.acceptedEvents + 1,
                lastFeedback: .wordFailed(answer),
                mode: state.mode
            )
        case .finalLadder(let step):
            let answer = state.puzzle?.answer ?? ""
            let failScore = Scoring.finalFailScore(kasa: state.kasa, failedStep: step)
            return RunState(
                phase: .finished(.finalFailed(step: step)),
                seed: state.seed,
                rng: state.rng,
                wordIndex: state.wordIndex,
                puzzle: nil,
                lock: nil,
                stageScores: state.stageScores,
                kasa: state.kasa,
                finalLevel: state.finalLevel,
                finalScore: failScore,
                usedWords: state.usedWords,
                deadlineMs: nil,
                finalLadderRemainingMs: 0,
                lastEventTimeMs: t,
                acceptedEvents: state.acceptedEvents + 1,
                lastFeedback: .wordFailed(answer),
                mode: state.mode
            )
        case .superWord:
            let answer = state.puzzle?.answer ?? ""
            let halved = Scoring.superScore(currentScore: state.finalScore, solved: false)
            return RunState(
                phase: .finished(.superLost),
                seed: state.seed,
                rng: state.rng,
                wordIndex: state.wordIndex,
                puzzle: nil,
                lock: nil,
                stageScores: state.stageScores,
                kasa: state.kasa,
                finalLevel: state.finalLevel,
                finalScore: halved,
                usedWords: state.usedWords,
                deadlineMs: nil,
                finalLadderRemainingMs: state.finalLadderRemainingMs,
                lastEventTimeMs: t,
                acceptedEvents: state.acceptedEvents + 1,
                lastFeedback: .wordFailed(answer),
                mode: state.mode
            )
        default:
            return state
        }
    }

    static func applyEvent(
        _ state: RunState,
        _ event: RunEvent,
        bank: WordBank,
        config: GameConfig
    ) -> RunState {
        switch event.kind {
        case .guess(let text):
            return handleGuess(state, text: text, at: event.t, bank: bank, config: config)
        case .skip:
            return handleSkip(state, at: event.t, bank: bank, config: config)
        case .bank:
            return handleBank(state, at: event.t)
        case .continue:
            return handleContinue(state, at: event.t, bank: bank, config: config)
        case .superAccept:
            return handleSuperAccept(state, at: event.t, bank: bank, config: config)
        case .superDecline:
            return handleSuperDecline(state, at: event.t)
        case .lockGuess(let text):
            return handleLockGuess(state, text: text, at: event.t, config: config)
        case .lockTick:
            return handleLockTick(state, at: event.t, config: config)
        case .start, .timeout:
            return ignoring(state)
        }
    }

    static func handleGuess(
        _ state: RunState,
        text: String,
        at t: Int,
        bank: WordBank,
        config: GameConfig
    ) -> RunState {
        guard let puzzle = state.puzzle else {
            return ignoring(state)
        }
        switch state.phase {
        case .stage, .stage3, .finalLadder, .superWord:
            break
        default:
            return ignoring(state)
        }

        let normalized = TurkishText.normalize(text)
        guard bank.isValidGuess(normalized, length: puzzle.length) else {
            return RunState(
                phase: state.phase,
                seed: state.seed,
                rng: state.rng,
                wordIndex: state.wordIndex,
                puzzle: puzzle,
                lock: state.lock,
                stageScores: state.stageScores,
                kasa: state.kasa,
                finalLevel: state.finalLevel,
                finalScore: state.finalScore,
                usedWords: state.usedWords,
                deadlineMs: state.deadlineMs,
                finalLadderRemainingMs: state.finalLadderRemainingMs,
                lastEventTimeMs: t,
                acceptedEvents: state.acceptedEvents + 1,
                lastFeedback: .invalidWord,
                mode: state.mode
            )
        }

        let evaluation = Evaluator.evaluate(guess: normalized, answer: puzzle.answer)
        let row = GuessRow(word: normalized, states: evaluation)
        let updatedHints = mergeHints(puzzle.hintRow, guess: normalized, states: evaluation)
        let attemptNumber = puzzle.rows.count + 1
        let remainingAttempts = puzzle.attemptsLeft - 1

        if normalized == puzzle.answer {
            return handleWordSolved(
                state,
                puzzle: puzzle,
                attempt: attemptNumber,
                at: t,
                bank: bank,
                config: config
            )
        }

        if remainingAttempts <= 0 {
            return handleWordExhausted(
                state,
                puzzle: puzzle,
                at: t,
                bank: bank,
                config: config
            )
        }

        let updatedPuzzle = WordPuzzleState(
            answer: puzzle.answer,
            rows: puzzle.rows + [row],
            hintRow: updatedHints,
            attemptsLeft: remainingAttempts,
            wordStartMs: puzzle.wordStartMs,
            wordTimeMs: puzzle.wordTimeMs,
            wordDeadlineMs: puzzle.wordDeadlineMs
        )
        return RunState(
            phase: state.phase,
            seed: state.seed,
            rng: state.rng,
            wordIndex: state.wordIndex,
            puzzle: updatedPuzzle,
            lock: state.lock,
            stageScores: state.stageScores,
            kasa: state.kasa,
            finalLevel: state.finalLevel,
            finalScore: state.finalScore,
            usedWords: state.usedWords,
            deadlineMs: state.deadlineMs,
            finalLadderRemainingMs: state.finalLadderRemainingMs,
            lastEventTimeMs: t,
            acceptedEvents: state.acceptedEvents + 1,
            lastFeedback: .guessEvaluated,
            mode: state.mode
        )
    }

    private static func mergeHints(
        _ existing: [Character?],
        guess: String,
        states: [LetterState]
    ) -> [Character?] {
        var result = existing
        let chars = Array(guess)
        for i in 0..<min(chars.count, states.count) where states[i] == .correct {
            if i < result.count {
                result[i] = chars[i]
            }
        }
        return result
    }
}
