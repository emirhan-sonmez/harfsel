extension RunEngine {
    static func handleSkip(
        _ state: RunState,
        at t: Int,
        bank: WordBank,
        config: GameConfig
    ) -> RunState {
        guard case .stage3 = state.phase,
              let puzzle = state.puzzle,
              let deadline = state.deadlineMs else {
            return ignoring(state)
        }
        let newDeadline = deadline - config.stage3SkipPenaltyMs
        if t >= newDeadline {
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
                lastFeedback: .wordSkipped(puzzle.answer)
            )
        }
        return advanceStage3Word(
            state,
            points: 0,
            deadlineMs: newDeadline,
            feedback: .wordSkipped(puzzle.answer),
            at: t,
            bank: bank,
            config: config
        )
    }

    static func handleContinue(
        _ state: RunState,
        at t: Int,
        bank: WordBank,
        config: GameConfig
    ) -> RunState {
        switch state.phase {
        case .stageResult(let stageIndex, let passed):
            return continueFromStageResult(state, stageIndex: stageIndex, passed: passed, at: t, bank: bank, config: config)
        case .finalChoice(let step):
            return continueFromFinalChoice(state, step: step, at: t, bank: bank, config: config)
        default:
            return ignoring(state)
        }
    }

    static func handleBank(_ state: RunState, at t: Int) -> RunState {
        guard case .finalChoice(let step) = state.phase else {
            return ignoring(state)
        }
        let score = Scoring.finalLevelScore(kasa: state.kasa, level: step + 1)
        return RunState(
            phase: .finished(.banked(step: step)),
            seed: state.seed,
            rng: state.rng,
            wordIndex: state.wordIndex,
            puzzle: nil,
            lock: nil,
            stageScores: state.stageScores,
            kasa: state.kasa,
            finalLevel: step + 1,
            finalScore: score,
            usedWords: state.usedWords,
            deadlineMs: nil,
            finalLadderRemainingMs: state.finalLadderRemainingMs,
            lastEventTimeMs: t,
            acceptedEvents: state.acceptedEvents + 1,
            lastFeedback: .none
        )
    }

    static func handleSuperAccept(
        _ state: RunState,
        at t: Int,
        bank: WordBank,
        config: GameConfig
    ) -> RunState {
        guard case .superOffer = state.phase else {
            return ignoring(state)
        }
        return dealPuzzleState(
            from: state,
            phase: .superWord,
            wordIndex: 0,
            length: config.superWordLength,
            wordTimeMs: config.superWordTimeMs,
            deadlineMs: t + config.superWordTimeMs,
            finalLevel: state.finalLevel,
            finalScore: state.finalScore,
            finalLadderRemainingMs: state.finalLadderRemainingMs,
            at: t,
            bank: bank,
            config: config
        )
    }

    static func handleSuperDecline(_ state: RunState, at t: Int) -> RunState {
        guard case .superOffer = state.phase else {
            return ignoring(state)
        }
        let score = Scoring.finalLevelScore(kasa: state.kasa, level: 3)
        return RunState(
            phase: .finished(.superDeclined),
            seed: state.seed,
            rng: state.rng,
            wordIndex: state.wordIndex,
            puzzle: nil,
            lock: nil,
            stageScores: state.stageScores,
            kasa: state.kasa,
            finalLevel: 3,
            finalScore: score,
            usedWords: state.usedWords,
            deadlineMs: nil,
            finalLadderRemainingMs: state.finalLadderRemainingMs,
            lastEventTimeMs: t,
            acceptedEvents: state.acceptedEvents + 1,
            lastFeedback: .none
        )
    }

    private static func continueFromStageResult(
        _ state: RunState,
        stageIndex: Int,
        passed: Bool,
        at t: Int,
        bank: WordBank,
        config: GameConfig
    ) -> RunState {
        if !passed {
            return RunState(
                phase: .finished(.eliminated(stage: stageIndex)),
                seed: state.seed,
                rng: state.rng,
                wordIndex: 0,
                puzzle: nil,
                lock: nil,
                stageScores: state.stageScores,
                kasa: state.kasa,
                finalLevel: 0,
                finalScore: 0,
                usedWords: state.usedWords,
                deadlineMs: nil,
                finalLadderRemainingMs: state.finalLadderRemainingMs,
                lastEventTimeMs: t,
                acceptedEvents: state.acceptedEvents + 1,
                lastFeedback: .none
            )
        }
        if stageIndex == 1 {
            return dealPuzzleState(
                from: state,
                phase: .stage(2),
                wordIndex: 0,
                length: config.stage2WordLength,
                wordTimeMs: config.stage2WordTimeMs,
                deadlineMs: t + config.stage2WordTimeMs,
                finalLevel: state.finalLevel,
                finalScore: state.finalScore,
                finalLadderRemainingMs: state.finalLadderRemainingMs,
                at: t,
                bank: bank,
                config: config
            )
        }
        if stageIndex == 2 {
            return dealPuzzleState(
                from: state,
                phase: .stage3,
                wordIndex: 0,
                length: config.stage3Lengths[0],
                wordTimeMs: config.stage3TotalTimeMs,
                deadlineMs: t + config.stage3TotalTimeMs,
                finalLevel: state.finalLevel,
                finalScore: state.finalScore,
                finalLadderRemainingMs: state.finalLadderRemainingMs,
                at: t,
                bank: bank,
                config: config
            )
        }
        return dealPuzzleState(
            from: state,
            phase: .finalLadder(0),
            wordIndex: 0,
            length: config.finalLadderLengths[0],
            wordTimeMs: config.finalLadderTimeMs,
            deadlineMs: t + config.finalLadderTimeMs,
            finalLevel: 0,
            finalScore: 0,
            finalLadderRemainingMs: config.finalLadderTimeMs,
            at: t,
            bank: bank,
            config: config
        )
    }

    private static func continueFromFinalChoice(
        _ state: RunState,
        step: Int,
        at t: Int,
        bank: WordBank,
        config: GameConfig
    ) -> RunState {
        let nextStep = step + 1
        guard nextStep < config.finalLadderLengths.count else {
            return ignoring(state)
        }
        return dealPuzzleState(
            from: state,
            phase: .finalLadder(nextStep),
            wordIndex: nextStep,
            length: config.finalLadderLengths[nextStep],
            wordTimeMs: config.finalLadderTimeMs,
            deadlineMs: t + state.finalLadderRemainingMs,
            finalLevel: state.finalLevel,
            finalScore: state.finalScore,
            finalLadderRemainingMs: state.finalLadderRemainingMs,
            at: t,
            bank: bank,
            config: config
        )
    }

    private static func dealPuzzleState(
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
            lastFeedback: .none
        )
    }
}
