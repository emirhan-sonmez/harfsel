extension RunEngine {
    static func handleWordSolved(
        _ state: RunState,
        puzzle: WordPuzzleState,
        attempt: Int,
        at t: Int,
        bank: WordBank,
        config: GameConfig
    ) -> RunState {
        switch state.phase {
        case .stage(let stageIndex):
            let remaining = max(0, (puzzle.wordDeadlineMs ?? t) - t)
            let points = Scoring.wordScore(
                length: puzzle.length,
                attempt: attempt,
                remainingMs: remaining,
                wordTimeMs: puzzle.wordTimeMs,
                config: config
            )
            return advanceAfterStageWord(
                state,
                stage: stageIndex,
                points: points,
                feedback: .wordSolved(points),
                at: t,
                bank: bank,
                config: config
            )
        case .stage3:
            let points = Scoring.stage3Score(
                length: puzzle.length,
                attempt: attempt,
                config: config
            )
            return advanceStage3Word(
                state,
                points: points,
                deadlineMs: state.deadlineMs ?? t,
                feedback: .wordSolved(points),
                at: t,
                bank: bank,
                config: config
            )
        case .finalLadder(let step):
            let level = step + 1
            let secured = Scoring.finalLevelScore(kasa: state.kasa, level: level)
            let remaining = max(0, (state.deadlineMs ?? t) - t)
            let nextPhase: RunPhase = step < config.finalLadderLengths.count - 1
                ? .finalChoice(step)
                : .superOffer
            return RunState(
                phase: nextPhase,
                seed: state.seed,
                rng: state.rng,
                wordIndex: state.wordIndex,
                puzzle: nil,
                lock: nil,
                stageScores: state.stageScores,
                kasa: state.kasa,
                finalLevel: level,
                finalScore: secured,
                usedWords: state.usedWords,
                deadlineMs: nil,
                finalLadderRemainingMs: remaining,
                lastEventTimeMs: t,
                acceptedEvents: state.acceptedEvents + 1,
                lastFeedback: .wordSolved(secured)
            )
        case .superWord:
            let doubled = Scoring.superScore(currentScore: state.finalScore, solved: true)
            return RunState(
                phase: .finished(.superWon),
                seed: state.seed,
                rng: state.rng,
                wordIndex: state.wordIndex,
                puzzle: nil,
                lock: nil,
                stageScores: state.stageScores,
                kasa: state.kasa,
                finalLevel: 4,
                finalScore: doubled,
                usedWords: state.usedWords,
                deadlineMs: nil,
                finalLadderRemainingMs: state.finalLadderRemainingMs,
                lastEventTimeMs: t,
                acceptedEvents: state.acceptedEvents + 1,
                lastFeedback: .wordSolved(doubled)
            )
        default:
            return ignoring(state)
        }
    }

    static func handleWordExhausted(
        _ state: RunState,
        puzzle: WordPuzzleState,
        at t: Int,
        bank: WordBank,
        config: GameConfig
    ) -> RunState {
        switch state.phase {
        case .stage(let stageIndex):
            return advanceAfterStageWord(
                state,
                stage: stageIndex,
                points: 0,
                feedback: .wordFailed(puzzle.answer),
                at: t,
                bank: bank,
                config: config
            )
        case .stage3:
            return advanceStage3Word(
                state,
                points: 0,
                deadlineMs: state.deadlineMs ?? t,
                feedback: .wordFailed(puzzle.answer),
                at: t,
                bank: bank,
                config: config
            )
        case .finalLadder(let step):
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
                finalLadderRemainingMs: max(0, (state.deadlineMs ?? t) - t),
                lastEventTimeMs: t,
                acceptedEvents: state.acceptedEvents + 1,
                lastFeedback: .wordFailed(puzzle.answer)
            )
        case .superWord:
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
                lastFeedback: .wordFailed(puzzle.answer)
            )
        default:
            return ignoring(state)
        }
    }

    static func advanceAfterStageWord(
        _ state: RunState,
        stage: Int,
        points: Int,
        feedback: RunFeedback,
        at t: Int,
        bank: WordBank,
        config: GameConfig
    ) -> RunState {
        var scores = state.stageScores
        scores[stage - 1] += points
        let kasa = scores.reduce(0, +)
        var rng = state.rng
        var used = state.usedWords

        let nextWordIndex = state.wordIndex + 1
        if nextWordIndex < config.stageWordCount(stage: stage) {
            let length = config.stageWordLength(stage: stage)
            let word = pickWord(from: bank.answers(length: length), usedWords: used, rng: &rng)
            used.append(word)
            let wordTime = config.stageWordTimeMs(stage: stage)
            let deadline = t + wordTime
            let puzzle = WordPuzzleState(
                answer: word,
                attemptsLeft: config.maxAttempts,
                wordStartMs: t,
                wordTimeMs: wordTime,
                wordDeadlineMs: deadline
            )
            return RunState(
                phase: .stage(stage),
                seed: state.seed,
                rng: rng,
                wordIndex: nextWordIndex,
                puzzle: puzzle,
                lock: nil,
                stageScores: scores,
                kasa: kasa,
                finalLevel: state.finalLevel,
                finalScore: state.finalScore,
                usedWords: used,
                deadlineMs: deadline,
                finalLadderRemainingMs: state.finalLadderRemainingMs,
                lastEventTimeMs: t,
                acceptedEvents: state.acceptedEvents + 1,
                lastFeedback: feedback
            )
        }

        let lockPool = bank.lockWords(lengths: config.lockLengths(stage: stage))
        let lockWord = pickWord(from: lockPool, usedWords: used, rng: &rng)
        used.append(lockWord)
        let revealOrder = makeLockRevealOrder(length: lockWord.count, rng: &rng)
        let maxValue = config.lockMaxValue(stage: stage)
        let lockState = LockWordState(
            answer: lockWord,
            maxValue: maxValue,
            startTimeMs: t,
            revealOrder: revealOrder,
            revealedPositions: [],
            currentValue: maxValue,
            lockoutUntilMs: nil
        )
        let lockDeadline = t + lockWord.count * config.lockRevealIntervalMs
        return RunState(
            phase: .lock(stage),
            seed: state.seed,
            rng: rng,
            wordIndex: 0,
            puzzle: nil,
            lock: lockState,
            stageScores: scores,
            kasa: kasa,
            finalLevel: state.finalLevel,
            finalScore: state.finalScore,
            usedWords: used,
            deadlineMs: lockDeadline,
            finalLadderRemainingMs: state.finalLadderRemainingMs,
            lastEventTimeMs: t,
            acceptedEvents: state.acceptedEvents + 1,
            lastFeedback: feedback
        )
    }

    static func advanceStage3Word(
        _ state: RunState,
        points: Int,
        deadlineMs: Int,
        feedback: RunFeedback,
        at t: Int,
        bank: WordBank,
        config: GameConfig
    ) -> RunState {
        var scores = state.stageScores
        scores[2] += points
        let kasa = scores.reduce(0, +)
        var rng = state.rng
        var used = state.usedWords

        let nextIndex = state.wordIndex + 1
        let length = config.stage3Lengths[nextIndex % config.stage3Lengths.count]
        let word = pickWord(from: bank.answers(length: length), usedWords: used, rng: &rng)
        used.append(word)
        let puzzle = WordPuzzleState(
            answer: word,
            attemptsLeft: config.maxAttempts,
            wordStartMs: t,
            wordTimeMs: config.stage3TotalTimeMs,
            wordDeadlineMs: deadlineMs
        )
        return RunState(
            phase: .stage3,
            seed: state.seed,
            rng: rng,
            wordIndex: nextIndex,
            puzzle: puzzle,
            lock: nil,
            stageScores: scores,
            kasa: kasa,
            finalLevel: state.finalLevel,
            finalScore: state.finalScore,
            usedWords: used,
            deadlineMs: deadlineMs,
            finalLadderRemainingMs: state.finalLadderRemainingMs,
            lastEventTimeMs: t,
            acceptedEvents: state.acceptedEvents + 1,
            lastFeedback: feedback
        )
    }
}
