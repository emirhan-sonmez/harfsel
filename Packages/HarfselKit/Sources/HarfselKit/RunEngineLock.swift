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
            deadlineMs: lockDeadlineMs(refreshed, config: config),
            finalLadderRemainingMs: state.finalLadderRemainingMs,
            lastEventTimeMs: t,
            acceptedEvents: state.acceptedEvents + 1,
            lastFeedback: .none,
            mode: state.mode
        )
    }

    static func handleLockHold(
        _ state: RunState,
        at t: Int,
        config: GameConfig
    ) -> RunState {
        guard case .lock = state.phase, let lock = state.lock else {
            return ignoring(state)
        }
        let refreshed = refreshLock(lock, at: t, config: config)
        let held = applyHold(refreshed, at: t, config: config)
        return lockStepState(state, lock: held, at: t, feedback: .none, config: config)
    }

    static func applyHold(
        _ lock: LockWordState,
        at t: Int,
        config: GameConfig
    ) -> LockWordState {
        let remainingCap = config.lockHoldCapMs - lock.pausedMs
        guard config.lockHoldMs > 0, lock.clockMs >= 0, remainingCap > 0 else {
            return lock
        }
        return lock.with(holdUntilMs: t + min(config.lockHoldMs, remainingCap))
    }

    static func lockDeadlineMs(_ lock: LockWordState, config: GameConfig) -> Int {
        let base = max(lock.syncMs, lock.holdUntilMs)
        return base + lock.length * config.lockRevealIntervalMs - lock.clockMs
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
            return lockStepState(state, lock: refreshed, at: t, feedback: .lockLockedOut, config: config)
        }

        let normalized = TurkishText.normalize(text)
        guard normalized.count == refreshed.length else {
            return lockStepState(state, lock: refreshed, at: t, feedback: .invalidWord, config: config)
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

        let lockedOut = refreshed.with(lockoutUntilMs: t + config.lockWrongGuessLockoutMs)
        return lockStepState(state, lock: lockedOut, at: t, feedback: .wrongLock, config: config)
    }

    static func refreshLock(
        _ lock: LockWordState,
        at t: Int,
        config: GameConfig
    ) -> LockWordState {
        let advanced = advanceLockClock(lock, to: t)
        let revealedCount = min(lock.length, max(0, advanced.clockMs) / config.lockRevealIntervalMs)
        let positions = Array(lock.revealOrder.prefix(revealedCount))
        let value = Scoring.lockValue(
            maxValue: lock.maxValue,
            length: lock.length,
            revealed: revealedCount
        )
        return advanced.with(revealedPositions: positions, currentValue: value)
    }

    static func advanceLockClock(_ lock: LockWordState, to t: Int) -> LockWordState {
        guard t > lock.syncMs else { return lock }
        let pausedEnd = min(t, max(lock.syncMs, lock.holdUntilMs))
        return lock.with(
            clockMs: lock.clockMs + (t - pausedEnd),
            syncMs: t,
            pausedMs: lock.pausedMs + (pausedEnd - lock.syncMs)
        )
    }

    static func lockStepState(
        _ state: RunState,
        lock: LockWordState,
        at t: Int,
        feedback: RunFeedback,
        config: GameConfig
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
            deadlineMs: lockDeadlineMs(lock, config: config),
            finalLadderRemainingMs: state.finalLadderRemainingMs,
            lastEventTimeMs: t,
            acceptedEvents: state.acceptedEvents + 1,
            lastFeedback: feedback,
            mode: state.mode
        )
    }
}
