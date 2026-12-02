extension RunEngine {
    static func dealPuzzleState(
        from state: RunState,
        phase: RunPhase,
        wordIndex: Int,
        length: Int,
        wordTimeMs: Int,
        deadlineMs: Int,
        finalLevel: Int,
        finalScore: Int,
        finalLadderRemainingMs: Int,
        at t: Int,
        bank: WordBank,
        config: GameConfig
    ) -> RunState {
        var rng = state.rng
        var used = state.usedWords
        let word = pickWord(from: bank.answers(length: length), usedWords: used, rng: &rng)
        used.append(word)
        let puzzle = WordPuzzleState(
            answer: word,
            attemptsLeft: config.maxAttempts,
            wordStartMs: t,
            wordTimeMs: wordTimeMs,
            wordDeadlineMs: deadlineMs
        )
        return RunState(
            phase: phase,
            seed: state.seed,
            rng: rng,
            wordIndex: wordIndex,
            puzzle: puzzle,
            lock: nil,
            stageScores: state.stageScores,
            kasa: state.kasa,
            finalLevel: finalLevel,
            finalScore: finalScore,
            usedWords: used,
            deadlineMs: deadlineMs,
            finalLadderRemainingMs: finalLadderRemainingMs,
            lastEventTimeMs: t,
            acceptedEvents: state.acceptedEvents + 1,
            lastFeedback: .none,
            mode: state.mode
        )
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
            let start = t + config.wordGapMs
            let deadline = start + wordTime
            let puzzle = WordPuzzleState(
                answer: word,
                attemptsLeft: config.maxAttempts,
                wordStartMs: start,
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
                lastFeedback: feedback,
                mode: state.mode
            )
        }

        let lockPool = bank.lockWords(lengths: config.lockLengths(stage: stage))
        let lockWord = pickWord(from: lockPool, usedWords: used, rng: &rng)
        used.append(lockWord)
        let revealOrder = makeLockRevealOrder(length: lockWord.count, rng: &rng)
        let maxValue = config.lockMaxValue(stage: stage)
        let lockStartMs = t + config.lockClueMs
        let lockState = LockWordState(
            answer: lockWord,
            maxValue: maxValue,
            startTimeMs: lockStartMs,
            revealOrder: revealOrder,
            revealedPositions: [],
            currentValue: maxValue,
            lockoutUntilMs: nil,
            clockMs: -config.lockClueMs,
            syncMs: t
        )
        let lockDeadline = lockDeadlineMs(lockState, config: config)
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
            lastFeedback: feedback,
            mode: state.mode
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
            lastFeedback: feedback,
            mode: state.mode
        )
    }
}
