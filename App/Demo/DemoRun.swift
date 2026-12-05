import Foundation
import HarfselKit

struct DemoRun: Sendable {
    let state: RunState
    let recorder: RunRecorder
    let timeMs: Int
    let wordsSolved: Int

    static let bank: WordBank = {
        let words: [Int: [String]] = [
            4: ["kale", "kare", "kase", "kafa", "kapı", "masa", "elma", "oyun", "akıl", "umut", "ince", "renk", "öykü", "harf"],
            5: ["kalem", "kelam", "deniz", "kitap", "bulut", "bahar", "orman", "güneş", "çiçek"],
            6: ["defter", "yaprak", "toprak", "bardak"],
            7: ["kelebek", "pencere", "arkadaş"]
        ]
        var lists: [WordListKind: [String]] = [:]
        for (length, values) in words { lists[.answer(length)] = values; lists[.valid(length)] = values }
        lists[.lock(9)] = ["gökkuşağı"]
        lists[.lock(10)] = ["bilgisayar", "kahverengi"]
        lists[.lock(11)] = ["kütüphaneci"]
        return WordBank(lists: lists)
    }()

    static func make(screen: String) -> DemoRun {
        let mode: GameMode = ["match", "match-finished", "match-result", "countdown"].contains(screen) ? .match : .solo
        let seed = (UInt64(1)...UInt64(200)).first {
            RunEngine.start(seed: $0, bank: bank).puzzle?.answer == "kale"
        } ?? 17
        var state = RunEngine.start(seed: seed, bank: bank, mode: mode)
        var recorder = RunRecorder(seed: seed, listsHash: bank.listsHash, mode: mode)
        state = RunEngine.reduce(state, .start(t: 0), bank: bank)
        var time = 0
        var wordsSolved = 0
        func send(_ kind: RunEvent.Kind, after delta: Int = 4200) {
            time += delta
            let event = RunEvent(t: time, kind: kind)
            recorder = recorder.appending(event)
            state = RunEngine.reduce(state, event, bank: bank)
            if case .wordSolved = state.lastFeedback { wordsSolved += 1 }
            if case .lockSolved = state.lastFeedback { wordsSolved += 1 }
        }
        func solve() {
            if let puzzle = state.puzzle { send(.guess(puzzle.answer)) }
            else if let lock = state.lock { send(.lockGuess(lock.answer), after: 3000) }
        }
        func clearStage(_ index: Int) {
            for _ in 0..<GameConfig.standard.stageWordCount(stage: index) { solve() }
        }
        switch screen {
        case "stage1", "stage1-hints":
            send(.guess("kare"), after: 8200)
            if screen == "stage1" { send(.guess("zzzz"), after: 1200) }
            if screen == "stage1-hints" { send(.guess("kase"), after: 5100) }
        case "lock":
            clearStage(1)
            send(.lockTick, after: 500)
        case "stage2", "transition", "stage3", "final", "final-choice", "result", "super", "match", "match-finished", "match-result":
            clearStage(1)
            solve()
            send(.continue, after: 2000)
            if screen == "stage2" || screen == "match" {
                let guess = bank.answers(length: 5).first { $0 != state.puzzle?.answer } ?? "kalem"
                send(.guess(guess), after: 11000)
                break
            }
            clearStage(2)
            solve()
            if screen == "transition" { break }
            send(.continue, after: 2000)
            for _ in 0..<6 { solve() }
            if screen == "stage3" {
                if let puzzle = state.puzzle,
                   let guess = bank.answers(length: puzzle.length).first(where: { $0 != puzzle.answer }) {
                    send(.guess(guess), after: 6500)
                }
                break
            }
            send(.timeout, after: max(0, (state.deadlineMs ?? time) - time))
            if state.isFinished { break }
            send(.continue, after: 2000)
            if screen == "match-result" || screen == "match-finished" { break }
            if screen == "final" { break }
            solve()
            if screen == "final-choice" { break }
            send(.continue, after: 2000)
            solve()
            send(.continue, after: 2000)
            solve()
            if screen == "super" { break }
            send(.superAccept, after: 2000)
            solve()
        default: break
        }
        let replayed = (try? RunReplayer.replay(log: recorder.buildLog(score: state.finalScore), bank: bank)) ?? state
        return DemoRun(state: replayed, recorder: recorder, timeMs: time, wordsSolved: wordsSolved)
    }
}
