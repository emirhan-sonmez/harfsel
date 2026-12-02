import Testing
@testable import HarfselKit

@Suite struct LockRevealTests {
    @Test func lockTicksRevealLettersOverTime() throws {
        let bank = try WordBank.bundled()
        var state = RunEngine.start(seed: 77, bank: bank)
        state = RunEngine.reduce(state, .start(t: 0), bank: bank)
        var t = 0
        for _ in 0..<5 {
            t += 3_000
            state = RunEngine.reduce(state, .guess(t: t, state.puzzle!.answer), bank: bank)
        }
        guard case .lock = state.phase, let lock = state.lock else { Issue.record("no lock \(state.phase)"); return }
        let start = lock.startTimeMs
        #expect(start == t + GameConfig.standard.lockClueMs)
        let midClue = RunEngine.reduce(state, .lockTick(t: t + 1_500), bank: bank)
        #expect(midClue.lock?.revealedPositions.isEmpty == true)
        #expect(midClue.lock?.currentValue == lock.maxValue)
        var counts: [Int] = []
        for step in stride(from: 250, through: 6_000, by: 250) {
            state = RunEngine.reduce(state, .lockTick(t: start + step), bank: bank)
            counts.append(state.lock?.revealedLetters.compactMap { $0 }.count ?? -1)
        }
        #expect(counts.last ?? 0 >= 3)
    }
}
