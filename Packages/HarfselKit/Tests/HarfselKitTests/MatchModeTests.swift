import Foundation
import Testing
@testable import HarfselKit

private struct MatchRunExpect: Codable, Equatable {
    let phase: String
    let kasa: Int
    let finalScore: Int
    let stageScores: [Int]
    let mode: String
}

private struct MatchRunEntry: Codable, Equatable {
    let log: RunLog
    let expect: MatchRunExpect
}

private struct MatchRunsFile: Codable, Equatable {
    let bank: [String: [String]]
    let runs: [MatchRunEntry]
}

@Suite struct MatchModeTests {
    private static func vectorsDirectory() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("docs/vectors")
    }

    private static func serializeBank(_ bank: WordBank) -> [String: [String]] {
        var result: [String: [String]] = [:]
        for (kind, words) in bank.lists {
            result[kind.filename] = words
        }
        return result
    }

    private static func deserializeBank(_ raw: [String: [String]]) -> WordBank {
        var lists: [WordListKind: [String]] = [:]
        for (filename, words) in raw {
            if let kind = WordListKind(filename: filename) {
                lists[kind] = words
            }
        }
        return WordBank(lists: lists)
    }

    private static func recordZeroScoreMatchRun(bank: WordBank) -> MatchRunEntry {
        let seed: UInt64 = 4004
        var state = RunEngine.start(seed: seed, bank: bank, mode: .match)
        var recorder = RunRecorder(seed: seed, listsHash: bank.listsHash, startTimeMs: 0, mode: .match)
        state = RunEngine.reduce(state, .start(t: 0), bank: bank)

        func apply(_ event: RunEvent) {
            recorder = recorder.appending(event)
            state = RunEngine.reduce(state, event, bank: bank)
        }

        for _ in 0..<5 {
            apply(.timeout(t: state.deadlineMs!))
        }
        apply(.timeout(t: state.deadlineMs!))
        apply(.continue(t: state.lastEventTimeMs + 3_000))

        for _ in 0..<5 {
            apply(.timeout(t: state.deadlineMs!))
        }
        apply(.timeout(t: state.deadlineMs!))
        apply(.continue(t: state.lastEventTimeMs + 3_000))

        apply(.timeout(t: state.deadlineMs!))
        apply(.continue(t: state.lastEventTimeMs + 3_000))

        return MatchRunEntry(
            log: recorder.buildLog(score: state.finalScore),
            expect: MatchRunExpect(
                phase: state.phase.canonicalName,
                kasa: state.kasa,
                finalScore: state.finalScore,
                stageScores: state.stageScores,
                mode: state.mode.rawValue
            )
        )
    }

    private static func recordMixedMatchRun(bank: WordBank) -> MatchRunEntry {
        let seed: UInt64 = 5005
        var state = RunEngine.start(seed: seed, bank: bank, mode: .match)
        var recorder = RunRecorder(seed: seed, listsHash: bank.listsHash, startTimeMs: 0, mode: .match)
        state = RunEngine.reduce(state, .start(t: 0), bank: bank)
        var t = 0

        func apply(_ event: RunEvent) {
            recorder = recorder.appending(event)
            state = RunEngine.reduce(state, event, bank: bank)
            t = event.t
        }

        apply(.guess(t: 2_000, "zzzz"))
        apply(.guess(t: 5_000, state.puzzle!.answer))
        for _ in 0..<4 {
            apply(.timeout(t: state.deadlineMs!))
        }
        apply(.lockTick(t: t + 1_500))
        apply(.lockGuess(t: t + 2_000, state.lock!.answer))
        apply(.continue(t: t + 3_000))

        let wrong5 = bank.answers(length: 5).first { $0 != state.puzzle!.answer }!
        apply(.guess(t: t + 3_000, wrong5))
        apply(.guess(t: t + 4_000, state.puzzle!.answer))
        for _ in 0..<4 {
            apply(.timeout(t: state.deadlineMs!))
        }
        let wrongLock = String(repeating: "a", count: state.lock!.length)
        apply(.lockGuess(t: t + 1_000, wrongLock))
        apply(.timeout(t: state.deadlineMs!))
        apply(.continue(t: t + 3_000))

        apply(.guess(t: t + 4_000, state.puzzle!.answer))
        apply(.skip(t: t + 3_000))
        apply(.guess(t: t + 5_000, state.puzzle!.answer))
        apply(.skip(t: state.deadlineMs! - 2_000))
        apply(.continue(t: t + 3_000))

        return MatchRunEntry(
            log: recorder.buildLog(score: state.finalScore),
            expect: MatchRunExpect(
                phase: state.phase.canonicalName,
                kasa: state.kasa,
                finalScore: state.finalScore,
                stageScores: state.stageScores,
                mode: state.mode.rawValue
            )
        )
    }

    private static func buildMatchRuns() -> MatchRunsFile {
        let bank = TestFixtures.makeBank()
        let profiles: [BalanceBotConfig] = [
            BalanceBotConfig(baseThinkTimeMs: 36_000, skill: 0.10, riskTolerance: 0.20),
            BalanceBotConfig(baseThinkTimeMs: 14_000, skill: 0.30, riskTolerance: 0.40),
            BalanceBotConfig(baseThinkTimeMs: 6_000, skill: 0.55, riskTolerance: 0.55),
            BalanceBotConfig(baseThinkTimeMs: 3_500, skill: 0.80, riskTolerance: 0.80),
            BalanceBotConfig(baseThinkTimeMs: 2_000, skill: 0.95, riskTolerance: 0.95)
        ]

        var entries: [MatchRunEntry] = [
            recordZeroScoreMatchRun(bank: bank),
            recordMixedMatchRun(bank: bank)
        ]

        for i in 0..<20 {
            let seed = UInt64(70_000 + i * 7919)
            let botSeed = UInt64(90_000 + i * 104729)
            let profile = profiles[i % profiles.count]
            let result = BalanceBot.playRun(
                seed: seed,
                botSeed: botSeed,
                bank: bank,
                botConfig: profile,
                mode: .match
            )
            let st = result.finalState
            entries.append(
                MatchRunEntry(
                    log: result.log,
                    expect: MatchRunExpect(
                        phase: st.phase.canonicalName,
                        kasa: st.kasa,
                        finalScore: st.finalScore,
                        stageScores: st.stageScores,
                        mode: st.mode.rawValue
                    )
                )
            )
        }

        return MatchRunsFile(bank: serializeBank(bank), runs: entries)
    }

    @Test func matchModeNeverEliminatesEvenWithZeroScores() throws {
        let bank = TestFixtures.makeBank()
        let entry = Self.recordZeroScoreMatchRun(bank: bank)
        #expect(entry.expect.phase == "finished:matchComplete")
        #expect(entry.expect.kasa == 0)
        #expect(entry.expect.finalScore == 0)
        #expect(entry.expect.stageScores == [0, 0, 0])
        #expect(entry.log.mode == .match)

        let replayed = try RunReplayer.replay(log: entry.log, bank: bank)
        #expect(replayed.mode == .match)
        #expect(replayed.phase == .finished(.matchComplete))
        #expect(replayed.finalScore == replayed.kasa)
        #expect(replayed.finalScore == 0)
    }

    @Test func matchModeEndsAfterStage3WithFinalScoreEqualKasa() throws {
        let bank = TestFixtures.makeBank()
        let entry = Self.recordMixedMatchRun(bank: bank)
        #expect(entry.expect.phase == "finished:matchComplete")
        #expect(entry.expect.kasa > 0)
        #expect(entry.expect.finalScore == entry.expect.kasa)
        #expect(entry.expect.stageScores[0] < GameConfig.standard.stage1Threshold)
        #expect(entry.expect.stageScores[1] < GameConfig.standard.stage2Threshold)
        #expect(entry.expect.stageScores[2] > 0)

        let replayed = try RunReplayer.replay(log: entry.log, bank: bank)
        #expect(replayed.phase == .finished(.matchComplete))
        #expect(replayed.finalScore == replayed.kasa)
    }

    @Test func runLogRoundTripWithAndWithoutModeKey() throws {
        let soloLog = RunLog(
            v: 1,
            lists: "0123456789ab",
            seed: 42,
            events: [.start(t: 0)],
            score: 100
        )
        let soloData = try JSONEncoder().encode(soloLog)
        let soloObj = try JSONSerialization.jsonObject(with: soloData) as? [String: Any]
        #expect(soloObj?["m"] == nil)
        #expect(try JSONDecoder().decode(RunLog.self, from: soloData) == soloLog)

        let matchLog = RunLog(
            v: 1,
            lists: "0123456789ab",
            seed: 42,
            events: [.start(t: 0)],
            score: 100,
            mode: .match
        )
        let matchData = try JSONEncoder().encode(matchLog)
        let matchObj = try JSONSerialization.jsonObject(with: matchData) as? [String: Any]
        #expect(matchObj?["m"] as? String == "match")
        let decodedMatch = try JSONDecoder().decode(RunLog.self, from: matchData)
        #expect(decodedMatch == matchLog)
        #expect(decodedMatch.mode == .match)

        let explicitSolo = Data(#"{"v":1,"lists":"0123456789ab","seed":"42","events":[],"score":0,"m":"solo"}"#.utf8)
        #expect(try JSONDecoder().decode(RunLog.self, from: explicitSolo).mode == .solo)

        let badMode = Data(#"{"v":1,"lists":"0123456789ab","seed":"42","events":[],"score":0,"m":"other"}"#.utf8)
        #expect(throws: Error.self) {
            _ = try JSONDecoder().decode(RunLog.self, from: badMode)
        }
    }

    @Test func matchModeDeterminism() throws {
        let bank = TestFixtures.makeBank()
        let config = BalanceBotConfig(baseThinkTimeMs: 4_500, skill: 0.65, riskTolerance: 0.5)
        let run1 = BalanceBot.playRun(seed: 12_345, botSeed: 67_890, bank: bank, botConfig: config, mode: .match)
        let run2 = BalanceBot.playRun(seed: 12_345, botSeed: 67_890, bank: bank, botConfig: config, mode: .match)
        #expect(run1 == run2)
        #expect(run1.finalState.phase == .finished(.matchComplete))
        #expect(run1.finalState.finalScore == run1.finalState.kasa)

        let replayed = try RunReplayer.replay(log: run1.log, bank: bank)
        #expect(replayed == run1.finalState)
    }

    @Test func matchRunVectorsMatchSwift() throws {
        let dir = Self.vectorsDirectory()
        let url = dir.appendingPathComponent("match-runs.json")
        let writeMode = ProcessInfo.processInfo.environment["HARFSEL_WRITE_VECTORS"] == "1"

        if writeMode {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(Self.buildMatchRuns())
            try data.write(to: url)
        }

        let data = try Data(contentsOf: url)
        let file = try JSONDecoder().decode(MatchRunsFile.self, from: data)
        let bank = Self.deserializeBank(file.bank)
        #expect(file.runs.count == 22)

        for entry in file.runs {
            #expect(entry.log.lists == bank.listsHash)
            #expect(entry.log.mode == .match)
            let replayed = try RunReplayer.replay(log: entry.log, bank: bank)
            #expect(replayed.mode == .match)
            #expect(replayed.phase.canonicalName == "finished:matchComplete")
            #expect(replayed.phase.canonicalName == entry.expect.phase)
            #expect(replayed.kasa == entry.expect.kasa)
            #expect(replayed.finalScore == entry.expect.finalScore)
            #expect(replayed.finalScore == replayed.kasa)
            #expect(replayed.stageScores == entry.expect.stageScores)
            #expect(replayed.finalScore == entry.log.score)
        }
    }
}
