extension RunEngine {
    static func handleLockTick(
        _ state: RunState,
        at t: Int,
        config: GameConfig
    ) -> RunState {
        guard case .lock = state.phase, let lock = state.lock else {
            return ignoring(state)
        }
        let refreshed = refreshLock(lock, at: t, config: config)
        return RunState(
            phase: state.phase,
            seed: state.seed,
            rng: state.rng,
            wordIndex: state.wordIndex,
            puzzle: nil,
            lock: refreshed,
            stageScores: state.stageScores,
            kasa: state.kasa,
            finalLevel: state.finalLevel,
            finalScore: state.finalScore,
            usedWords: state.usedWords,
            deadlineMs: state.deadlineMs,
            finalLadderRemainingMs: state.finalLadderRemainingMs,
            lastEventTimeMs: t,
            acceptedEvents: state.acceptedEvents + 1,
            lastFeedback: .none,
            mode: state.mode
        )
    }

    static func handleLockGuess(
        _ state: RunState,
        text: String,
        at t: Int,
        config: GameConfig
    ) -> RunState {
        guard case .lock(let stageIndex) = state.phase, let lock = state.lock else {
            return ignoring(state)
        }
        let refreshed = refreshLock(lock, at: t, config: config)
        if let lockoutUntil = refreshed.lockoutUntilMs, t < lockoutUntil {
            return lockStepState(state, lock: refreshed, at: t, feedback: .lockLockedOut)
        }

        let normalized = TurkishText.normalize(text)
        guard normalized.count == refreshed.length else {
            return lockStepState(state, lock: refreshed, at: t, feedback: .invalidWord)
        }

        if normalized == refreshed.answer {
            let points = refreshed.currentValue
            var scores = state.stageScores
            scores[stageIndex - 1] += points
            let kasa = scores.reduce(0, +)
            let passed = state.mode == .match || scores[stageIndex - 1] >= config.stageThreshold(stage: stageIndex)
            return RunState(
                phase: .stageResult(stageIndex, passed),
                seed: state.seed,
                rng: state.rng,
                wordIndex: state.wordIndex,
                puzzle: nil,
                lock: nil,
                stageScores: scores,
                kasa: kasa,
                finalLevel: state.finalLevel,
                finalScore: state.finalScore,
                usedWords: state.usedWords,
                deadlineMs: nil,
                finalLadderRemainingMs: state.finalLadderRemainingMs,
                lastEventTimeMs: t,
                acceptedEvents: state.acceptedEvents + 1,
                lastFeedback: .lockSolved(points),
                mode: state.mode
            )
        }

        let lockedOut = LockWordState(
            answer: refreshed.answer,
            maxValue: refreshed.maxValue,
            startTimeMs: refreshed.startTimeMs,
            revealOrder: refreshed.revealOrder,
            revealedPositions: refreshed.revealedPositions,
            currentValue: refreshed.currentValue,
            lockoutUntilMs: t + config.lockWrongGuessLockoutMs
        )
        return lockStepState(state, lock: lockedOut, at: t, feedback: .wrongLock)
    }

    static func refreshLock(
        _ lock: LockWordState,
        at t: Int,
        config: GameConfig
    ) -> LockWordState {
        let elapsed = max(0, t - lock.startTimeMs)
        let revealedCount = min(lock.length, elapsed / config.lockRevealIntervalMs)
        let positions = Array(lock.revealOrder.prefix(revealedCount))
        let value = Scoring.lockValue(
            maxValue: lock.maxValue,
            length: lock.length,
            revealed: revealedCount
        )
        return LockWordState(
            answer: lock.answer,
            maxValue: lock.maxValue,
            startTimeMs: lock.startTimeMs,
            revealOrder: lock.revealOrder,
            revealedPositions: positions,
            currentValue: value,
            lockoutUntilMs: lock.lockoutUntilMs
        )
    }

    private static func lockStepState(
        _ state: RunState,
        lock: LockWordState,
        at t: Int,
        feedback: RunFeedback
    ) -> RunState {
        RunState(
            phase: state.phase,
            seed: state.seed,
            rng: state.rng,
            wordIndex: state.wordIndex,
            puzzle: nil,
            lock: lock,
            stageScores: state.stageScores,
            kasa: state.kasa,
            finalLevel: state.finalLevel,
            finalScore: state.finalScore,
            usedWords: state.usedWords,
            deadlineMs: state.deadlineMs,
            finalLadderRemainingMs: state.finalLadderRemainingMs,
            lastEventTimeMs: t,
            acceptedEvents: state.acceptedEvents + 1,
            lastFeedback: feedback,
            mode: state.mode
        )
    }
}
