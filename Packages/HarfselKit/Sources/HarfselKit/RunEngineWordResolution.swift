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
                lastFeedback: .wordSolved(secured),
                mode: state.mode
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
                lastFeedback: .wordSolved(doubled),
                mode: state.mode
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
                lastFeedback: .wordFailed(puzzle.answer),
                mode: state.mode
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
                lastFeedback: .wordFailed(puzzle.answer),
                mode: state.mode
            )
        default:
            return ignoring(state)
        }
    }
}
