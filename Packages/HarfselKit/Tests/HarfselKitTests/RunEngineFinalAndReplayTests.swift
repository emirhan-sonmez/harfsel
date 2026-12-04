import Foundation
import Testing
@testable import HarfselKit

@Suite struct RunEngineFinalAndReplayTests {
    @Test func finalLadderBankContinueAndFailAtEveryStep() {
        let bank = TestFixtures.makeBank()
        let (finalStart, startT) = TestFixtures.advanceToFinal(seed: 88, stage3Solves: 2, bank: bank)
        #expect(finalStart.phase == .finalLadder(0))
        #expect(finalStart.puzzle?.length == 4)
        let kasa = finalStart.kasa
        #expect(kasa > 0)

        let failStep0 = RunEngine.reduce(finalStart, .timeout(t: finalStart.deadlineMs!), bank: bank)
        #expect(failStep0.phase == .finished(.finalFailed(step: 0)))
        #expect(failStep0.finalScore == Scoring.finalFailScore(kasa: kasa, failedStep: 0))

        let afterWord0 = RunEngine.reduce(
            finalStart,
            .guess(t: startT + 10_000, finalStart.puzzle!.answer),
            bank: bank
        )
        #expect(afterWord0.phase == .finalChoice(0))
        #expect(afterWord0.finalLadderRemainingMs == 80_000)
        #expect(afterWord0.deadlineMs == nil)

        let banked0 = RunEngine.reduce(afterWord0, .bank(t: startT + 12_000), bank: bank)
        #expect(banked0.phase == .finished(.banked(step: 0)))
        #expect(banked0.finalScore == Scoring.finalLevelScore(kasa: kasa, level: 1))

        let step1 = RunEngine.reduce(afterWord0, .continue(t: startT + 15_000), bank: bank)
        #expect(step1.phase == .finalLadder(1))
        #expect(step1.puzzle?.length == 5)
        #expect(step1.deadlineMs == startT + 15_000 + 80_000)

        let failStep1 = RunEngine.reduce(step1, .timeout(t: step1.deadlineMs!), bank: bank)
        #expect(failStep1.phase == .finished(.finalFailed(step: 1)))
        #expect(failStep1.finalScore == Scoring.finalFailScore(kasa: kasa, failedStep: 1))

        let afterWord1 = RunEngine.reduce(
            step1,
            .guess(t: startT + 25_000, step1.puzzle!.answer),
            bank: bank
        )
        #expect(afterWord1.phase == .finalChoice(1))
        #expect(afterWord1.finalLadderRemainingMs == 70_000)

        let banked1 = RunEngine.reduce(afterWord1, .bank(t: startT + 26_000), bank: bank)
        #expect(banked1.phase == .finished(.banked(step: 1)))
        #expect(banked1.finalScore == kasa)

        let step2 = RunEngine.reduce(afterWord1, .continue(t: startT + 30_000), bank: bank)
        #expect(step2.phase == .finalLadder(2))
        #expect(step2.puzzle?.length == 6)

        let failStep2 = RunEngine.reduce(step2, .timeout(t: step2.deadlineMs!), bank: bank)
        #expect(failStep2.phase == .finished(.finalFailed(step: 2)))
        #expect(failStep2.finalScore == Scoring.finalFailScore(kasa: kasa, failedStep: 2))

        let offer = RunEngine.reduce(
            step2,
            .guess(t: startT + 40_000, step2.puzzle!.answer),
            bank: bank
        )
        #expect(offer.phase == .superOffer)
        #expect(offer.finalScore == kasa * 2)

        let declined = RunEngine.reduce(offer, .superDecline(t: startT + 41_000), bank: bank)
        #expect(declined.phase == .finished(.superDeclined))
        #expect(declined.finalScore == kasa * 2)

        let superStart = RunEngine.reduce(offer, .superAccept(t: startT + 41_000), bank: bank)
        #expect(superStart.phase == .superWord)
        #expect(superStart.puzzle?.length == 7)
        #expect(superStart.deadlineMs == startT + 41_000 + 60_000)

        let superWon = RunEngine.reduce(
            superStart,
            .guess(t: startT + 50_000, superStart.puzzle!.answer),
            bank: bank
        )
        #expect(superWon.phase == .finished(.superWon))
        #expect(superWon.finalScore == kasa * 4)

        let superLost = RunEngine.reduce(
            superStart,
            .timeout(t: superStart.deadlineMs!),
            bank: bank
        )
        #expect(superLost.phase == .finished(.superLost))
        #expect(superLost.finalScore == kasa)

        var invalidFailFinal = finalStart
        for i in 1...5 {
            invalidFailFinal = RunEngine.reduce(
                invalidFailFinal,
                .guess(t: startT + i * 1_000, "zzzz"),
                bank: bank
            )
        }
        #expect(invalidFailFinal.phase == .finished(.finalFailed(step: 0)))
        #expect(invalidFailFinal.lastFeedback == .wordFailed(finalStart.puzzle!.answer))
        #expect(invalidFailFinal.finalScore == Scoring.finalFailScore(kasa: kasa, failedStep: 0))

        var invalidFailSuper = superStart
        for i in 1...5 {
            invalidFailSuper = RunEngine.reduce(
                invalidFailSuper,
                .guess(t: startT + 41_000 + i * 1_000, "zzzzzzz"),
                bank: bank
            )
        }
        #expect(invalidFailSuper.phase == .finished(.superLost))
        #expect(invalidFailSuper.lastFeedback == .wordFailed(superStart.puzzle!.answer))
        #expect(invalidFailSuper.finalScore == kasa)
    }

    @Test func monotonicTimestampsAndInvalidPhaseEventsIgnored() {
        let bank = TestFixtures.makeBank()
        var state = RunEngine.start(seed: 101, bank: bank)
        state = RunEngine.reduce(state, .guess(t: 5_000, "zzzz"), bank: bank)
        #expect(state.lastEventTimeMs == 5_000)

        let backInTime = RunEngine.reduce(state, .guess(t: 4_999, state.puzzle!.answer), bank: bank)
        #expect(backInTime.lastFeedback == .ignored)
        #expect(backInTime.lastEventTimeMs == 5_000)
        #expect(backInTime.wordIndex == 0)

        let wrongPhase = RunEngine.reduce(state, .bank(t: 6_000), bank: bank)
        #expect(wrongPhase.lastFeedback == .ignored)
        #expect(wrongPhase.lastEventTimeMs == 5_000)
        #expect(wrongPhase.phase == .stage(1))
    }

    @Test func runLogJsonExactKeyNamesAndRoundTrip() throws {
        let seed = UInt64.max - 7
        let log = RunLog(
            v: 1,
            lists: "0123456789ab",
            seed: seed,
            events: [
                .start(t: 0),
                .guess(t: 4_210, "kale"),
                .timeout(t: 45_000),
                .lockTick(t: 46_500),
                .lockGuess(t: 47_000, "bilgisayar"),
                .continue(t: 48_000),
                .skip(t: 52_000),
                .bank(t: 60_000),
                .superAccept(t: 61_000),
                .superDecline(t: 62_000)
            ],
            score: 12_345
        )

        let data = try JSONEncoder().encode(log)
        let jsonObject = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        #expect(jsonObject != nil)
        #expect(Set(jsonObject!.keys) == Set(["v", "lists", "seed", "events", "score"]))
        #expect(jsonObject?["v"] as? Int == 1)
        #expect(jsonObject?["lists"] as? String == "0123456789ab")
        #expect(jsonObject?["seed"] as? String == String(seed))
        #expect(jsonObject?["score"] as? Int == 12_345)

        let events = jsonObject?["events"] as? [[String: Any]]
        #expect(events?.count == 10)
        #expect(Set(events![0].keys) == Set(["t", "e"]))
        #expect(events![0]["e"] as? String == "start")
        #expect(Set(events![1].keys) == Set(["t", "e", "s"]))
        #expect(events![1]["e"] as? String == "guess")
        #expect(events![1]["s"] as? String == "kale")

        let decoded = try JSONDecoder().decode(RunLog.self, from: data)
        #expect(decoded == log)
    }

    @Test func determinismAndReplayValidation() throws {
        let bank = TestFixtures.makeBank()
        let botRun = BalanceBot.playRun(
            seed: 999,
            botSeed: 777,
            bank: bank,
            botConfig: BalanceBotConfig(baseThinkTimeMs: 4_000, skill: 0.75, riskTolerance: 0.6)
        )

        let replay1 = try RunReplayer.replay(log: botRun.log, bank: bank)
        let replay2 = try RunReplayer.replay(log: botRun.log, bank: bank)
        #expect(replay1 == replay2)
        #expect(replay1 == botRun.finalState)
        #expect(replay1.finalScore == botRun.log.score)

        let badHashLog = RunLog(
            v: RunLog.currentVersion,
            lists: "deadbeefcafe",
            seed: botRun.log.seed,
            events: botRun.log.events,
            score: botRun.log.score
        )
        do {
            _ = try RunReplayer.replay(log: badHashLog, bank: bank)
            Issue.record("Expected listsHashMismatch")
        } catch let error as RunReplayError {
            #expect(error == .listsHashMismatch(expected: bank.listsHash, actual: "deadbeefcafe"))
        }

        let badVersionLog = RunLog(
            v: 99,
            lists: bank.listsHash,
            seed: botRun.log.seed,
            events: botRun.log.events,
            score: botRun.log.score
        )
        do {
            _ = try RunReplayer.replay(log: badVersionLog, bank: bank)
            Issue.record("Expected unsupportedVersion")
        } catch let error as RunReplayError {
            #expect(error == .unsupportedVersion(99))
        }
    }
}
