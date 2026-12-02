import Foundation
import Testing
@testable import HarfselKit

private struct HoldExpect: Codable, Equatable {
    let phase: String
    let kasa: Int
    let finalScore: Int
    let stageScores: [Int]
}

private struct HoldVector: Codable, Equatable {
    let bank: [String: [String]]
    let log: RunLog
    let expect: HoldExpect
}

@Suite struct RuleVersionTests {
    private static let vectorFiles = ["run-hold.json", "run-v2.json"]

    private static func vectorsDirectory() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("docs/vectors")
    }

    private static func serialize(_ bank: WordBank) -> [String: [String]] {
        var result: [String: [String]] = [:]
        for (kind, words) in bank.lists { result[kind.filename] = words }
        return result
    }

    private static func deserialize(_ raw: [String: [String]]) -> WordBank {
        var lists: [WordListKind: [String]] = [:]
        for (filename, words) in raw {
            if let kind = WordListKind(filename: filename) { lists[kind] = words }
        }
        return WordBank(lists: lists)
    }

    private static func vector(bank: WordBank, log: RunLog, state: RunState) -> HoldVector {
        HoldVector(
            bank: serialize(bank),
            log: log,
            expect: HoldExpect(
                phase: state.phase.canonicalName,
                kasa: state.kasa,
                finalScore: state.finalScore,
                stageScores: state.stageScores
            )
        )
    }

    private static func recordHoldVector(bank: WordBank) -> HoldVector {
        let seed: UInt64 = 4004
        var state = RunEngine.start(seed: seed, bank: bank)
        var recorder = RunRecorder(seed: seed, listsHash: bank.listsHash)
        state = RunEngine.reduce(state, .start(t: 0), bank: bank)

        func apply(_ event: RunEvent) {
            recorder = recorder.appending(event)
            state = RunEngine.reduce(state, event, bank: bank)
        }

        for _ in 0..<3 {
            apply(.guess(t: state.lastEventTimeMs + 3_000, state.puzzle!.answer))
        }
        let entryT = state.lastEventTimeMs
        let start = state.lock!.startTimeMs
        apply(.lockHold(t: entryT + 1_000))
        apply(.lockHold(t: start + 1_000))
        apply(.lockHold(t: start + 1_400))
        apply(.lockTick(t: start + 2_000))
        apply(.lockGuess(t: start + 2_500, String(repeating: "a", count: state.lock!.length)))
        apply(.lockHold(t: start + 2_600))
        apply(.lockGuess(t: start + 5_000, state.lock!.answer))
        apply(.continue(t: state.lastEventTimeMs + 500))

        for _ in 0..<3 {
            apply(.timeout(t: state.deadlineMs!))
        }
        let start2 = state.lock!.startTimeMs
        for i in 0..<20 {
            apply(.lockHold(t: start2 + i * 700))
        }
        apply(.lockTick(t: start2 + state.lock!.length * 1_500 + 5_000))
        apply(.timeout(t: state.deadlineMs!))
        apply(.continue(t: state.lastEventTimeMs + 500))
        return vector(bank: bank, log: recorder.buildLog(score: state.finalScore), state: state)
    }

    private static func recordV2Vector(bank: WordBank) -> HoldVector {
        let config = GameConfig.forVersion(2)
        let result = BalanceBot.playRun(
            seed: 4242,
            botSeed: 777,
            bank: bank,
            config: config,
            botConfig: BalanceBotConfig(baseThinkTimeMs: 3_500, skill: 0.8, riskTolerance: 0.8)
        )
        let log = RunLog(
            v: 2,
            lists: result.log.lists,
            seed: result.log.seed,
            events: result.log.events,
            score: result.finalState.finalScore
        )
        return vector(bank: bank, log: log, state: result.finalState)
    }

    @Test func goldenVectorsReplayWithTheirVersionRules() throws {
        let dir = Self.vectorsDirectory()
        let bank = TestFixtures.makeBank()
        if ProcessInfo.processInfo.environment["HARFSEL_WRITE_VECTORS"] == "1" {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let pairs = [Self.recordHoldVector(bank: bank), Self.recordV2Vector(bank: bank)]
            for (name, item) in zip(Self.vectorFiles, pairs) {
                try encoder.encode(item).write(to: dir.appendingPathComponent(name))
            }
            let versions = (1...3).map { Self.versionSummary($0) }
            try encoder.encode(versions).write(to: dir.appendingPathComponent("versions.json"))
        }
        for name in Self.vectorFiles {
            let data = try Data(contentsOf: dir.appendingPathComponent(name))
            let item = try JSONDecoder().decode(HoldVector.self, from: data)
            let replayed = try RunReplayer.replay(log: item.log, bank: Self.deserialize(item.bank))
            #expect(replayed.phase.canonicalName == item.expect.phase)
            #expect(replayed.kasa == item.expect.kasa)
            #expect(replayed.finalScore == item.expect.finalScore)
            #expect(replayed.stageScores == item.expect.stageScores)
            #expect(replayed.finalScore == item.log.score)
            if name == "run-hold.json" {
                #expect(item.log.v == 3)
                #expect(item.log.events.filter { $0.kind == .lockHold }.count == 24)
                #expect(item.expect.phase == "finished:eliminated:2")
                #expect(item.expect.finalScore == item.expect.kasa)
                #expect(item.expect.kasa > 0)
            } else {
                #expect(item.log.v == 2)
            }
        }
    }

    private static func versionSummary(_ v: Int) -> [String: Int] {
        let c = GameConfig.forVersion(v)
        return [
            "v": v,
            "stage1WordCount": c.stage1WordCount,
            "stage2WordCount": c.stage2WordCount,
            "stage1Threshold": c.stage1Threshold,
            "stage2Threshold": c.stage2Threshold,
            "wordGapMs": c.wordGapMs,
            "lockHoldMs": c.lockHoldMs,
            "lockHoldCapMs": c.lockHoldCapMs,
            "eliminatedKeepsKasa": c.eliminatedKeepsKasa ? 1 : 0
        ]
    }

    @Test func versionsMapToExpectedConfigs() {
        #expect(GameConfig.forVersion(3) == .standard)
        for v in 1...2 {
            let c = GameConfig.forVersion(v)
            #expect(c.stage1WordCount == 5)
            #expect(c.stage2WordCount == 5)
            #expect(c.stage1Threshold == 550)
            #expect(c.stage2Threshold == 950)
            #expect(c.lockHoldMs == 0)
            #expect(!c.eliminatedKeepsKasa)
        }
        #expect(GameConfig.forVersion(1).wordGapMs == 0)
        #expect(GameConfig.forVersion(2).wordGapMs == 1_800)
        #expect(GameConfig.standard.stage1WordCount == 3)
        #expect(GameConfig.standard.stage2Threshold == 570)
        #expect(GameConfig.standard.lockHoldMs == 800)
        #expect(GameConfig.standard.lockHoldCapMs == 10_000)
    }

    @Test func eliminationScoreFollowsVersionRules() throws {
        let bank = TestFixtures.makeBank()
        for (v, keeps) in [(1, false), (2, false), (3, true)] {
            let config = GameConfig.forVersion(v)
            var (state, t) = TestFixtures.advanceToLock1(seed: 33, solveCount: 1, bank: bank, config: config)
            state = RunEngine.reduce(state, .timeout(t: state.deadlineMs!), bank: bank, config: config)
            t = state.lastEventTimeMs + 500
            state = RunEngine.reduce(state, .continue(t: t), bank: bank, config: config)
            #expect(state.phase == .finished(.eliminated(stage: 1)))
            #expect(state.kasa > 0)
            #expect(state.finalScore == (keeps ? state.kasa : 0))
        }
    }

    @Test func replayerAcceptsVersionsOneToThreeOnly() throws {
        let bank = TestFixtures.makeBank()
        for v in 1...3 {
            let log = RunLog(v: v, lists: bank.listsHash, seed: 1, events: [.start(t: 0)], score: 0)
            _ = try RunReplayer.replay(log: log, bank: bank)
        }
        for v in [0, 4] {
            let log = RunLog(v: v, lists: bank.listsHash, seed: 1, events: [.start(t: 0)], score: 0)
            #expect(throws: RunReplayError.unsupportedVersion(v)) {
                try RunReplayer.replay(log: log, bank: bank)
            }
        }
        #expect(RunLog.currentVersion == 3)
    }
}
