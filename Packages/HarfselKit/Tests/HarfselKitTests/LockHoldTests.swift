import Foundation
import Testing
@testable import HarfselKit

@Suite struct LockHoldTests {
    private static func lockEntry(config: GameConfig = .standard) -> (state: RunState, entryT: Int, start: Int) {
        let bank = TestFixtures.makeBank()
        let (state, t) = TestFixtures.advanceToLock1(seed: 91, solveCount: 3, bank: bank, config: config)
        return (state, t, state.lock!.startTimeMs)
    }

    private static func step(_ state: RunState, _ event: RunEvent, config: GameConfig = .standard) -> RunState {
        RunEngine.reduce(state, event, bank: TestFixtures.makeBank(), config: config)
    }

    @Test func holdPausesRevealsValueAndMovesDeadline() {
        let (entry, _, start) = Self.lockEntry()
        let length = entry.lock!.length
        let baseDeadline = entry.deadlineMs!
        #expect(baseDeadline == start + length * 1_500)

        var held = Self.step(entry, .lockHold(t: start + 1_000))
        #expect(held.deadlineMs == baseDeadline + 800)
        #expect(held.lock?.holdUntilMs == start + 1_800)

        held = Self.step(held, .lockTick(t: start + 1_500))
        #expect(held.lock?.revealedPositions.isEmpty == true)
        #expect(held.lock?.currentValue == held.lock?.maxValue)
        #expect(held.lock?.clockMs == 1_000)

        let plain = Self.step(entry, .lockTick(t: start + 1_500))
        #expect(plain.lock?.revealedPositions.count == 1)

        held = Self.step(held, .lockTick(t: start + 2_300))
        #expect(held.lock?.clockMs == 1_500)
        #expect(held.lock?.revealedPositions.count == 1)
        #expect(held.deadlineMs == baseDeadline + 800)
    }

    @Test func holdDuringCluePhaseIsIgnored() {
        let (entry, entryT, _) = Self.lockEntry()
        let held = Self.step(entry, .lockHold(t: entryT + 1_000))
        #expect(held.lock?.holdUntilMs == 0)
        #expect(held.deadlineMs == entry.deadlineMs)
        #expect(held.lastEventTimeMs == entryT + 1_000)
    }

    @Test func holdsDoNotStackAndOnlyPausedTimeCounts() {
        let (entry, _, start) = Self.lockEntry()
        var state = Self.step(entry, .lockHold(t: start + 1_000))
        state = Self.step(state, .lockHold(t: start + 1_400))
        #expect(state.lock?.holdUntilMs == start + 2_200)
        state = Self.step(state, .lockTick(t: start + 3_000))
        #expect(state.lock?.pausedMs == 1_200)
        #expect(state.lock?.clockMs == 1_800)
        #expect(state.deadlineMs == entry.deadlineMs! + 1_200)
    }

    @Test func holdCapLimitsTotalPause() {
        let config = GameConfig(lockHoldCapMs: 1_000)
        let (entry, _, start) = Self.lockEntry(config: config)
        var state = Self.step(entry, .lockHold(t: start + 500), config: config)
        #expect(state.lock?.holdUntilMs == start + 1_300)
        state = Self.step(state, .lockHold(t: start + 1_400), config: config)
        #expect(state.lock?.pausedMs == 800)
        #expect(state.lock?.holdUntilMs == start + 1_600)
        state = Self.step(state, .lockHold(t: start + 2_000), config: config)
        #expect(state.lock?.pausedMs == 1_000)
        #expect(state.lock?.holdUntilMs == start + 1_600)
        #expect(state.deadlineMs == entry.deadlineMs! + 1_000)
    }

    @Test func zeroHoldMsMatchesPlainTicks() {
        let config = GameConfig(lockHoldMs: 0)
        let (entry, _, start) = Self.lockEntry(config: config)
        let held = Self.step(entry, .lockHold(t: start + 1_000), config: config)
        #expect(held.deadlineMs == entry.deadlineMs)
        let a = Self.step(held, .lockTick(t: start + 4_000), config: config)
        let b = Self.step(entry, .lockTick(t: start + 4_000), config: config)
        #expect(a.lock == b.lock)
    }

    @Test func lockSurvivesOldDeadlineAndFailsAtMovedOne() {
        let (entry, _, start) = Self.lockEntry()
        let oldDeadline = entry.deadlineMs!
        var state = Self.step(entry, .lockHold(t: start + 1_000))
        state = Self.step(state, .lockTick(t: oldDeadline))
        #expect(state.phase == .lock(1))
        state = Self.step(state, .lockTick(t: oldDeadline + 799))
        #expect(state.phase == .lock(1))
        state = Self.step(state, .lockTick(t: oldDeadline + 800))
        #expect(state.phase == .stageResult(1, true))
    }

    @Test func lockStateAndEventRoundTripThroughJson() throws {
        let (entry, _, start) = Self.lockEntry()
        let state = Self.step(entry, .lockHold(t: start + 1_000))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(RunState.self, from: data) == state)
        let eventData = try JSONEncoder().encode(RunEvent.lockHold(t: 77))
        #expect(String(decoding: eventData, as: UTF8.self).contains("\"e\":\"lockHold\""))
        #expect(try JSONDecoder().decode(RunEvent.self, from: eventData) == .lockHold(t: 77))
    }

    @Test func holdOutsideLockPhaseIsIgnored() {
        let bank = TestFixtures.makeBank()
        let initial = RunEngine.reduce(RunEngine.start(seed: 5, bank: bank), .start(t: 0), bank: bank)
        let after = RunEngine.reduce(initial, .lockHold(t: 1_000), bank: bank)
        #expect(after.lastFeedback == .ignored)
    }
}
