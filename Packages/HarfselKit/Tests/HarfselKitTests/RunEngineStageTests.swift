import Testing
@testable import HarfselKit

@Suite struct RunEngineStageTests {
    @Test func hintRowStartsWithFirstLetterAndAccumulatesKnownPositions() {
        let bank = WordBank(lists: [
            .answer(5): ["kalem"],
            .valid(5): ["kalem", "kader", "bilet"],
            .answer(4): ["kale"],
            .valid(4): ["kale"],
            .lock(9): ["karadeniz"],
            .lock(10): ["bilgisayar"]
        ])
        let config = GameConfig(stage1WordLength: 5)
        var state = RunEngine.start(seed: 1, bank: bank, config: config)
        #expect(state.puzzle?.hintRow == ["k", nil, nil, nil, nil])

        state = RunEngine.reduce(state, .guess(t: 1_000, "kader"), bank: bank, config: config)
        #expect(state.puzzle?.hintRow == ["k", "a", nil, "e", nil])

        state = RunEngine.reduce(state, .guess(t: 2_000, "bilet"), bank: bank, config: config)
        #expect(state.puzzle?.hintRow == ["k", "a", "l", "e", nil])
        #expect(state.puzzle?.attemptsLeft == 3)
    }

    @Test func invalidWordConsumesAttemptAndWrongLengthIsIgnored() {
        let bank = TestFixtures.makeBank()
        var state = RunEngine.start(seed: 7, bank: bank)
        let answer = state.puzzle!.answer
        let initialHint = state.puzzle!.hintRow

        state = RunEngine.reduce(state, .guess(t: 500, "kal"), bank: bank)
        #expect(state.lastFeedback == .ignored)
        #expect(state.puzzle?.attemptsLeft == 5)
        #expect(state.puzzle?.rows.isEmpty == true)

        state = RunEngine.reduce(state, .guess(t: 700, "kalem"), bank: bank)
        #expect(state.lastFeedback == .ignored)
        #expect(state.puzzle?.attemptsLeft == 5)
        #expect(state.puzzle?.rows.isEmpty == true)

        state = RunEngine.reduce(state, .guess(t: 1_000, "zzzz"), bank: bank)
        #expect(state.lastFeedback == .invalidWord)
        #expect(state.puzzle?.attemptsLeft == 4)
        #expect(state.puzzle?.rows.count == 1)
        #expect(state.puzzle?.rows.first == GuessRow(word: "zzzz", states: [.invalid, .invalid, .invalid, .invalid]))
        #expect(state.puzzle?.hintRow == initialHint)
        #expect(Evaluator.keyboardStates(rows: state.puzzle!.rows).isEmpty)

        let solved = RunEngine.reduce(state, .guess(t: 5_000, answer), bank: bank)
        let expected = Scoring.wordScore(length: 4, attempt: 2, remainingMs: 40_000, wordTimeMs: 45_000)
        #expect(solved.lastFeedback == .wordSolved(expected))
        #expect(solved.stageScores[0] == expected)
    }

    @Test func lastAttemptInvalidWordFailsWord() {
        let bank = TestFixtures.makeBank()
        var state = RunEngine.start(seed: 11, bank: bank)
        let firstAnswer = state.puzzle!.answer
        let wrongGuess = bank.answers(length: 4).first { $0 != firstAnswer }!

        for i in 1...4 {
            state = RunEngine.reduce(state, .guess(t: i * 1_000, wrongGuess), bank: bank)
        }
        #expect(state.puzzle?.attemptsLeft == 1)

        state = RunEngine.reduce(state, .guess(t: 5_000, "zzzz"), bank: bank)
        #expect(state.lastFeedback == .wordFailed(firstAnswer))
        #expect(state.wordIndex == 1)
        #expect(state.stageScores[0] == 0)
        #expect(state.puzzle?.attemptsLeft == 5)
    }

    @Test func attemptExhaustionFailsWordAndAdvances() {
        let bank = TestFixtures.makeBank()
        var state = RunEngine.start(seed: 11, bank: bank)
        let firstAnswer = state.puzzle!.answer
        let wrongGuess = bank.answers(length: 4).first { $0 != firstAnswer }!

        for i in 1...5 {
            state = RunEngine.reduce(state, .guess(t: i * 1_000, wrongGuess), bank: bank)
        }

        #expect(state.lastFeedback == .wordFailed(firstAnswer))
        #expect(state.wordIndex == 1)
        #expect(state.stageScores[0] == 0)
        #expect(state.puzzle?.answer != firstAnswer)
        #expect(state.puzzle?.attemptsLeft == 5)
    }

    @Test func wordGapDelaysNextWordAndIgnoresEarlyGuesses() {
        let bank = TestFixtures.makeBank()
        let initial = RunEngine.reduce(RunEngine.start(seed: 31, bank: bank), .start(t: 0), bank: bank)
        let solved = RunEngine.reduce(initial, .guess(t: 3_000, initial.puzzle!.answer), bank: bank)
        #expect(solved.puzzle!.wordStartMs == 4_800)
        #expect(solved.deadlineMs == 4_800 + 45_000)
        let early = RunEngine.reduce(solved, .guess(t: 4_000, solved.puzzle!.answer), bank: bank)
        #expect(early.lastFeedback == .ignored)
        #expect(early.wordIndex == 1)
        let onTime = RunEngine.reduce(solved, .guess(t: 4_800, solved.puzzle!.answer), bank: bank)
        #expect(onTime.wordIndex == 2)
        #expect(onTime.stageScores[0] - solved.stageScores[0] == Scoring.wordScore(length: 4, attempt: 1, remainingMs: 45_000, wordTimeMs: 45_000))
    }

    @Test func lateEventAppliesTimeoutFirstThenEvent() {
        let bank = TestFixtures.makeBank()
        let initial = RunEngine.start(seed: 22, bank: bank)
        let firstAnswer = initial.puzzle!.answer

        let ignoredEarlyTimeout = RunEngine.reduce(initial, .timeout(t: 44_999), bank: bank)
        #expect(ignoredEarlyTimeout.wordIndex == 0)
        #expect(ignoredEarlyTimeout.lastFeedback == .ignored)

        let afterExplicitTimeout = RunEngine.reduce(initial, .timeout(t: 45_000), bank: bank)
        let secondAnswer = afterExplicitTimeout.puzzle!.answer
        #expect(secondAnswer != firstAnswer)

        let viaLateGuess = RunEngine.reduce(initial, .guess(t: 50_000, secondAnswer), bank: bank)
        #expect(viaLateGuess.wordIndex == 2)
        let expectedPoints = Scoring.wordScore(
            length: 4,
            attempt: 1,
            remainingMs: 41_800,
            wordTimeMs: 45_000
        )
        #expect(viaLateGuess.stageScores[0] == expectedPoints)
        #expect(viaLateGuess.lastFeedback == .wordSolved(expectedPoints))
    }

    @Test func stageThresholdPassAndFail() {
        let bank = TestFixtures.makeBank()

        var (passState, t1) = TestFixtures.advanceToLock1(seed: 33, solveCount: 3, bank: bank)
        let lock1Answer = passState.lock!.answer
        t1 += 1_500
        passState = RunEngine.reduce(passState, .lockGuess(t: t1, lock1Answer), bank: bank)
        #expect(passState.phase == .stageResult(1, true))
        t1 += 500
        passState = RunEngine.reduce(passState, .continue(t: t1), bank: bank)
        #expect(passState.phase == .stage(2))

        var (failState, _) = TestFixtures.advanceToLock1(seed: 33, solveCount: 1, bank: bank)
        let failDeadline = failState.deadlineMs!
        failState = RunEngine.reduce(failState, .timeout(t: failDeadline), bank: bank)
        #expect(failState.phase == .stageResult(1, false))
        failState = RunEngine.reduce(failState, .continue(t: failDeadline + 500), bank: bank)
        #expect(failState.phase == .finished(.eliminated(stage: 1)))
        #expect(failState.finalScore == failState.kasa)
        #expect(failState.kasa == failState.stageScores[0])

        var stage2Fail = passState
        for _ in 0..<3 {
            stage2Fail = RunEngine.reduce(stage2Fail, .timeout(t: stage2Fail.deadlineMs!), bank: bank)
        }
        #expect(stage2Fail.phase == .lock(2))
        stage2Fail = RunEngine.reduce(stage2Fail, .timeout(t: stage2Fail.deadlineMs!), bank: bank)
        #expect(stage2Fail.phase == .stageResult(2, false))
        stage2Fail = RunEngine.reduce(
            stage2Fail,
            .continue(t: stage2Fail.lastEventTimeMs + 500),
            bank: bank
        )
        #expect(stage2Fail.phase == .finished(.eliminated(stage: 2)))
        #expect(stage2Fail.finalScore == stage2Fail.kasa)
    }

    @Test func lockWordRevealTimingLockoutAndEndsAtZero() {
        let bank = WordBank(lists: [
            .answer(4): ["kale", "masa", "elma", "gemi", "hava"],
            .valid(4): ["kale", "masa", "elma", "gemi", "hava"],
            .lock(10): ["bilgisayar"]
        ])

        var (state, entryT) = TestFixtures.advanceToLock1(seed: 55, solveCount: 5, bank: bank)
        let revealStartT = entryT + GameConfig.standard.lockClueMs
        #expect(state.phase == .lock(1))
        #expect(state.lock?.length == 10)
        #expect(state.lock?.startTimeMs == revealStartT)
        #expect(state.deadlineMs == revealStartT + 15_000)
        #expect(state.lock?.revealOrder.first != 0)
        #expect(state.lock?.currentValue == 300)
        #expect(state.lock?.revealedPositions.isEmpty == true)

        let solvedDuringClue = RunEngine.reduce(state, .lockGuess(t: entryT + 1_000, "bilgisayar"), bank: bank)
        #expect(solvedDuringClue.phase == .stageResult(1, true))
        #expect(solvedDuringClue.lastFeedback == .lockSolved(300))

        state = RunEngine.reduce(state, .lockTick(t: entryT + 2_999), bank: bank)
        #expect(state.lock?.revealedPositions.count == 0)
        #expect(state.lock?.currentValue == 300)

        state = RunEngine.reduce(state, .lockTick(t: revealStartT + 1_499), bank: bank)
        #expect(state.lock?.revealedPositions.count == 0)
        #expect(state.lock?.currentValue == 300)

        state = RunEngine.reduce(state, .lockTick(t: revealStartT + 1_500), bank: bank)
        #expect(state.lock?.revealedPositions.count == 1)
        #expect(state.lock?.currentValue == 270)

        state = RunEngine.reduce(state, .lockTick(t: revealStartT + 3_000), bank: bank)
        #expect(state.lock?.revealedPositions.count == 2)
        #expect(state.lock?.currentValue == 240)

        state = RunEngine.reduce(state, .lockGuess(t: revealStartT + 3_100, "cumhuriyet"), bank: bank)
        #expect(state.lastFeedback == .wrongLock)
        #expect(state.lock?.lockoutUntilMs == revealStartT + 5_100)

        let duringLockout = RunEngine.reduce(
            state,
            .lockGuess(t: revealStartT + 4_500, "bilgisayar"),
            bank: bank
        )
        #expect(duringLockout.lastFeedback == .lockLockedOut)
        #expect(duringLockout.phase == .lock(1))

        let solvedAfterLockout = RunEngine.reduce(
            duringLockout,
            .lockGuess(t: revealStartT + 5_100, "BİLGİSAYAR"),
            bank: bank
        )
        #expect(solvedAfterLockout.phase == .stageResult(1, true))
        #expect(solvedAfterLockout.lastFeedback == .lockSolved(210))

        let expired = RunEngine.reduce(state, .timeout(t: revealStartT + 15_000), bank: bank)
        #expect(expired.phase == .stageResult(1, true))
        #expect(expired.lastFeedback == .lockFailed("bilgisayar"))
        #expect(expired.stageScores[0] == state.stageScores[0])
    }

    @Test func lockRevealOrderNeverStartsWithZeroAcrossManySeeds() {
        for seed in UInt64(1)...UInt64(200) {
            var rng = SeededRandom(seed: seed)
            let order = RunEngine.makeLockRevealOrder(length: 9, rng: &rng)
            #expect(order.count == 9)
            #expect(Set(order) == Set(0..<9))
            #expect(order[0] != 0)
        }
    }

    @Test func stage3AlternatesLengthsSkipPenaltyAndGlobalTimer() {
        let bank = TestFixtures.makeBank()
        var (state, t) = TestFixtures.advanceToStage3(seed: 77, bank: bank)
        #expect(state.phase == .stage3)
        #expect(state.puzzle?.length == 4)
        let initialDeadline = state.deadlineMs!
        #expect(initialDeadline == t + 120_000)

        let skippedAnswer = state.puzzle!.answer
        t += 3_000
        state = RunEngine.reduce(state, .skip(t: t), bank: bank)
        #expect(state.lastFeedback == .wordSkipped(skippedAnswer))
        #expect(state.deadlineMs == initialDeadline - 5_000)
        #expect(state.puzzle?.length == 5)
        #expect(state.stageScores[2] == 0)

        t += 4_000
        let fiveAnswer = state.puzzle!.answer
        state = RunEngine.reduce(state, .guess(t: t, "zzzzz"), bank: bank)
        #expect(state.lastFeedback == .invalidWord)
        #expect(state.puzzle?.rows.count == 1)
        #expect(state.puzzle?.rows.first?.states == [.invalid, .invalid, .invalid, .invalid, .invalid])
        t += 2_000
        state = RunEngine.reduce(state, .guess(t: t, fiveAnswer), bank: bank)
        #expect(state.stageScores[2] == Scoring.stage3Score(length: 5, attempt: 2))
        #expect(state.puzzle?.length == 4)

        var exhaustedS3 = state
        let failedS3Answer = exhaustedS3.puzzle!.answer
        for i in 1...5 {
            exhaustedS3 = RunEngine.reduce(exhaustedS3, .guess(t: t + i * 1_000, "zzzz"), bank: bank)
        }
        #expect(exhaustedS3.lastFeedback == .wordFailed(failedS3Answer))
        #expect(exhaustedS3.puzzle?.length == 5)
        #expect(exhaustedS3.stageScores[2] == state.stageScores[2])

        let expired = RunEngine.reduce(state, .timeout(t: state.deadlineMs!), bank: bank)
        #expect(expired.phase == .stageResult(3, true))

        let nearEnd = state.deadlineMs! - 2_000
        let skipEndsStage3 = RunEngine.reduce(state, .skip(t: nearEnd), bank: bank)
        #expect(skipEndsStage3.phase == .stageResult(3, true))
    }
}
