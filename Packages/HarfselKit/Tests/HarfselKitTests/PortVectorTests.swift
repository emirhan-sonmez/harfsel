import Foundation
import Testing
@testable import HarfselKit

private struct RngVector: Codable, Equatable {
    let seed: String
    let outputs: [String]
}

private struct PermutationVector: Codable, Equatable {
    let seed: String
    let n: Int
    let result: [Int]
}

private struct LockOrderVector: Codable, Equatable {
    let seed: String
    let length: Int
    let order: [Int]
}

private struct NormalizeVector: Codable, Equatable {
    let input: String
    let normalized: String
    let displayed: String
    let isWord: Bool
}

private struct EvaluatorVector: Codable, Equatable {
    let guess: String
    let answer: String
    let states: [String]
}

private struct RoundHalfUpVector: Codable, Equatable {
    let numerator: Int
    let denominator: Int
    let expected: Int
}

private struct WordScoreVector: Codable, Equatable {
    let length: Int
    let attempt: Int
    let remainingMs: Int
    let wordTimeMs: Int
    let expected: Int
}

private struct Stage3ScoreVector: Codable, Equatable {
    let length: Int
    let attempt: Int
    let expected: Int
}

private struct LockValueVector: Codable, Equatable {
    let maxValue: Int
    let length: Int
    let revealed: Int
    let expected: Int
}

private struct FinalLevelScoreVector: Codable, Equatable {
    let kasa: Int
    let level: Int
    let expected: Int
}

private struct FinalFailScoreVector: Codable, Equatable {
    let kasa: Int
    let failedStep: Int
    let expected: Int
}

private struct SuperScoreVector: Codable, Equatable {
    let currentScore: Int
    let solved: Bool
    let expected: Int
}

private struct ScoringVectors: Codable, Equatable {
    let roundHalfUp: [RoundHalfUpVector]
    let wordScore: [WordScoreVector]
    let stage3Score: [Stage3ScoreVector]
    let lockValue: [LockValueVector]
    let finalLevelScore: [FinalLevelScoreVector]
    let finalFailScore: [FinalFailScoreVector]
    let superScore: [SuperScoreVector]
}

private struct PrimitivesFile: Codable, Equatable {
    let rng: [RngVector]
    let permutations: [PermutationVector]
    let lockRevealOrders: [LockOrderVector]
    let normalize: [NormalizeVector]
    let evaluator: [EvaluatorVector]
    let scoring: ScoringVectors
}

private struct RandomRunExpect: Codable, Equatable {
    let phase: String
    let kasa: Int
    let finalScore: Int
    let stageScores: [Int]
}

private struct RandomRunEntry: Codable, Equatable {
    let log: RunLog
    let expect: RandomRunExpect
}

private struct RandomRunsFile: Codable, Equatable {
    let bank: [String: [String]]
    let runs: [RandomRunEntry]
}

@Suite struct PortVectorTests {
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

    private static func buildPrimitives() -> PrimitivesFile {
        let rngSeeds: [UInt64] = [0, 1, 42, 1001, UInt64.max]
        let rngVectors = rngSeeds.map { seed -> RngVector in
            var rng = SeededRandom(seed: seed)
            let outputs = (0..<10).map { _ in String(rng.next()) }
            return RngVector(seed: String(seed), outputs: outputs)
        }

        let permSpecs: [(UInt64, Int)] = [
            (0, 0), (0, 1), (0, 9), (1, 10), (42, 11), (1001, 10), (2002, 11), (UInt64.max, 12)
        ]
        let permVectors = permSpecs.map { seed, n -> PermutationVector in
            var rng = SeededRandom(seed: seed)
            return PermutationVector(seed: String(seed), n: n, result: rng.permutation(n))
        }

        let lockSpecs: [(UInt64, Int)] = [
            (0, 1), (0, 2), (0, 9), (1, 9), (7, 10), (42, 10), (1001, 9), (2002, 11), (3003, 10), (UInt64.max, 9)
        ]
        let lockVectors = lockSpecs.map { seed, length -> LockOrderVector in
            var rng = SeededRandom(seed: seed)
            return LockOrderVector(
                seed: String(seed),
                length: length,
                order: RunEngine.makeLockRevealOrder(length: length, rng: &rng)
            )
        }

        let normalizeInputs = [
            "İSTANBUL",
            "IĞDIR",
            "İiIı",
            "I\u{0307}stanbul",
            "i\u{0307}ncir",
            "âîûÂÎÛ",
            "Âlem Îman Ûfuk",
            "c\u{0327}ay",
            "C\u{0327}AY",
            "g\u{0306}o\u{0308}s\u{0327}u\u{0308}",
            "a\u{0302}i\u{0302}u\u{0302}",
            "k\u{0307}a\u{0301}i\u{0307}\u{0307}ı\u{0307}abc",
            "Çiçek-123! Ördek, Şehir.",
            "",
            "kalem",
            "KALEM",
            "kal em",
            "kalem1",
            "ışıkğöşüç"
        ]
        let normalizeVectors = normalizeInputs.map { input in
            NormalizeVector(
                input: input,
                normalized: TurkishText.normalize(input),
                displayed: TurkishText.display(input),
                isWord: TurkishText.isWord(input)
            )
        }

        let evalSpecs: [(String, String)] = [
            ("kekek", "kalem"),
            ("aaaaa", "anane"),
            ("naaan", "anane"),
            ("anane", "anane"),
            ("bbbbb", "anane"),
            ("çiçek", "çekiç"),
            ("ışığı", "ığdır"),
            ("aabbb", "bbaaa"),
            ("aaa", "aaaa"),
            ("ağaç", "ağaç"),
            ("kasa", "saat")
        ]
        let evalVectors = evalSpecs.map { guess, answer in
            EvaluatorVector(
                guess: guess,
                answer: answer,
                states: Evaluator.evaluate(guess: guess, answer: answer).map(\.rawValue)
            )
        }

        let roundSpecs: [(Int, Int)] = [
            (0, 2), (1, 2), (2, 2), (3, 2), (1, 4), (2, 4), (3, 4), (-1, 2), (135, 2), (45, 2)
        ]
        let roundVectors = roundSpecs.map { n, d in
            RoundHalfUpVector(numerator: n, denominator: d, expected: Scoring.roundHalfUp(numerator: n, denominator: d))
        }

        let wordScoreSpecs: [(Int, Int, Int, Int)] = [
            (4, 1, 45_000, 45_000),
            (4, 1, 0, 45_000),
            (4, 2, 22_500, 45_000),
            (4, 3, 10_000, 45_000),
            (4, 4, 1, 45_000),
            (4, 5, 0, 45_000),
            (4, 0, 45_000, 45_000),
            (4, 6, 45_000, 45_000),
            (4, 1, -100, 45_000),
            (4, 1, 90_000, 45_000),
            (4, 1, 10_000, 0),
            (5, 1, 60_000, 60_000),
            (5, 2, 30_000, 60_000),
            (5, 3, 15_000, 60_000),
            (5, 4, 5_000, 60_000),
            (5, 5, 0, 60_000),
            (6, 1, 30_000, 60_000)
        ]
        let wordScoreVectors = wordScoreSpecs.map { l, a, rem, wt in
            WordScoreVector(
                length: l,
                attempt: a,
                remainingMs: rem,
                wordTimeMs: wt,
                expected: Scoring.wordScore(length: l, attempt: a, remainingMs: rem, wordTimeMs: wt)
            )
        }

        let stage3Specs: [(Int, Int)] = [
            (4, 1), (4, 2), (4, 3), (4, 4), (4, 5), (4, 6),
            (5, 1), (5, 2), (5, 3), (5, 4), (5, 5), (6, 1)
        ]
        let stage3Vectors = stage3Specs.map { l, a in
            Stage3ScoreVector(length: l, attempt: a, expected: Scoring.stage3Score(length: l, attempt: a))
        }

        let lockValSpecs: [(Int, Int, Int)] = [
            (300, 10, 0), (300, 10, 1), (300, 10, 2), (300, 10, 10), (300, 9, 1),
            (450, 11, 3), (450, 11, 11), (300, 0, 0), (0, 10, 0), (300, 10, -1)
        ]
        let lockValVectors = lockValSpecs.map { mv, l, rev in
            LockValueVector(maxValue: mv, length: l, revealed: rev, expected: Scoring.lockValue(maxValue: mv, length: l, revealed: rev))
        }

        let finalLevelSpecs: [(Int, Int)] = [
            (0, 1), (1001, 0), (1001, 1), (1001, 2), (1001, 3), (1001, 4), (1001, 5), (1002, 1)
        ]
        let finalLevelVectors = finalLevelSpecs.map { k, lvl in
            FinalLevelScoreVector(kasa: k, level: lvl, expected: Scoring.finalLevelScore(kasa: k, level: lvl))
        }

        let finalFailSpecs: [(Int, Int)] = [
            (0, 0), (1001, 0), (1002, 0), (1001, 1), (1001, 2), (1001, 3), (1003, 0)
        ]
        let finalFailVectors = finalFailSpecs.map { k, step in
            FinalFailScoreVector(kasa: k, failedStep: step, expected: Scoring.finalFailScore(kasa: k, failedStep: step))
        }

        let superSpecs: [(Int, Bool)] = [
            (0, true), (0, false), (2001, true), (2001, false), (2002, true), (2002, false)
        ]
        let superVectors = superSpecs.map { cur, solved in
            SuperScoreVector(currentScore: cur, solved: solved, expected: Scoring.superScore(currentScore: cur, solved: solved))
        }

        return PrimitivesFile(
            rng: rngVectors,
            permutations: permVectors,
            lockRevealOrders: lockVectors,
            normalize: normalizeVectors,
            evaluator: evalVectors,
            scoring: ScoringVectors(
                roundHalfUp: roundVectors,
                wordScore: wordScoreVectors,
                stage3Score: stage3Vectors,
                lockValue: lockValVectors,
                finalLevelScore: finalLevelVectors,
                finalFailScore: finalFailVectors,
                superScore: superVectors
            )
        )
    }

    private static func buildRandomRuns() throws -> RandomRunsFile {
        let bank = TestFixtures.makeBank()
        let profiles: [BalanceBotConfig] = [
            BalanceBotConfig(baseThinkTimeMs: 36_000, skill: 0.10, riskTolerance: 0.20),
            BalanceBotConfig(baseThinkTimeMs: 22_000, skill: 0.25, riskTolerance: 0.40),
            BalanceBotConfig(baseThinkTimeMs: 5_500, skill: 0.55, riskTolerance: 0.55),
            BalanceBotConfig(baseThinkTimeMs: 3_500, skill: 0.78, riskTolerance: 0.85),
            BalanceBotConfig(baseThinkTimeMs: 2_000, skill: 0.95, riskTolerance: 0.95)
        ]

        var entries: [RandomRunEntry] = []
        for i in 0..<50 {
            let seed = UInt64(10_000 + i * 7919)
            let botSeed = UInt64(50_000 + i * 104729)
            let profile = profiles[i % profiles.count]
            let result = BalanceBot.playRun(
                seed: seed,
                botSeed: botSeed,
                bank: bank,
                botConfig: profile
            )

            var events = result.log.events
            if i % 5 == 0 {
                let badWords = ["zzzz", "İ\u{0307}BAD", "ab", "ÖĞÜŞÇ123"]
                let bad = badWords[(i / 5) % badWords.count]
                for idx in 1..<events.count {
                    if case .guess = events[idx].kind {
                        let prevT = events[idx - 1].t
                        let nextT = events[idx].t
                        if nextT - prevT >= 1_000 {
                            events.insert(.guess(t: prevT + 500, bad), at: idx)
                            break
                        }
                    }
                }
            }

            if i % 5 == 2 || i % 5 == 3 {
                var probe = RunEngine.start(seed: seed, bank: bank)
                var insertIdx: Int?
                var insertTime: Int?
                for idx in 0..<events.count {
                    let ev = events[idx]
                    if case .stage3 = probe.phase,
                       case .timeout = ev.kind,
                       let deadline = probe.deadlineMs,
                       idx > 0 {
                        let prevT = events[idx - 1].t
                        if i % 5 == 2, deadline - prevT >= 8_000 {
                            insertIdx = idx
                            insertTime = prevT + 1_000
                            break
                        }
                        if i % 5 == 3, deadline - prevT >= 3_000 {
                            insertIdx = idx
                            insertTime = deadline - 2_000
                            break
                        }
                    }
                    probe = RunEngine.reduce(probe, ev, bank: bank)
                }
                if let idx = insertIdx, let skipT = insertTime {
                    events.insert(.skip(t: skipT), at: idx)
                }
            }

            let candidateLog = RunLog(
                v: result.log.v,
                lists: result.log.lists,
                seed: result.log.seed,
                events: events,
                score: 0
            )
            let replayed = try RunReplayer.replay(log: candidateLog, bank: bank)
            let finalLog = RunLog(
                v: candidateLog.v,
                lists: candidateLog.lists,
                seed: candidateLog.seed,
                events: candidateLog.events,
                score: replayed.finalScore
            )
            entries.append(
                RandomRunEntry(
                    log: finalLog,
                    expect: RandomRunExpect(
                        phase: replayed.phase.canonicalName,
                        kasa: replayed.kasa,
                        finalScore: replayed.finalScore,
                        stageScores: replayed.stageScores
                    )
                )
            )
        }

        return RandomRunsFile(bank: serializeBank(bank), runs: entries)
    }

    @Test func primitiveVectorsMatchSwift() throws {
        let dir = Self.vectorsDirectory()
        let url = dir.appendingPathComponent("primitives.json")
        let writeMode = ProcessInfo.processInfo.environment["HARFSEL_WRITE_VECTORS"] == "1"

        if writeMode {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(Self.buildPrimitives())
            try data.write(to: url)
        }

        let data = try Data(contentsOf: url)
        let loaded = try JSONDecoder().decode(PrimitivesFile.self, from: data)
        let expected = Self.buildPrimitives()
        #expect(loaded == expected)
    }

    @Test func randomRunVectorsMatchSwiftAndCoverAllOutcomes() throws {
        let dir = Self.vectorsDirectory()
        let url = dir.appendingPathComponent("random-runs.json")
        let writeMode = ProcessInfo.processInfo.environment["HARFSEL_WRITE_VECTORS"] == "1"

        if writeMode {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(Self.buildRandomRuns())
            try data.write(to: url)
        }

        let data = try Data(contentsOf: url)
        let file = try JSONDecoder().decode(RandomRunsFile.self, from: data)
        let bank = Self.deserializeBank(file.bank)
        #expect(file.runs.count == 50)

        var hasElim = false
        var hasFinal = false
        var hasSuper = false
        var hasSkip = false
        var hasTimeout = false
        var hasInvalid = false

        for entry in file.runs {
            #expect(entry.log.lists == bank.listsHash)
            let replayed = try RunReplayer.replay(log: entry.log, bank: bank)
            #expect(replayed.phase.canonicalName == entry.expect.phase)
            #expect(replayed.kasa == entry.expect.kasa)
            #expect(replayed.finalScore == entry.expect.finalScore)
            #expect(replayed.stageScores == entry.expect.stageScores)
            #expect(replayed.finalScore == entry.log.score)

            if entry.expect.phase.hasPrefix("finished:eliminated:") { hasElim = true }
            if entry.expect.phase.hasPrefix("finished:banked:") || entry.expect.phase.hasPrefix("finished:finalFailed:") {
                hasFinal = true
            }
            if entry.expect.phase == "finished:superWon" || entry.expect.phase == "finished:superLost" || entry.expect.phase == "finished:superDeclined" {
                hasSuper = true
            }
            var state = RunEngine.start(seed: entry.log.seed, bank: bank)
            for event in entry.log.events {
                if case .skip = event.kind { hasSkip = true }
                if case .timeout = event.kind { hasTimeout = true }
                state = RunEngine.reduce(state, event, bank: bank)
                if state.lastFeedback == .invalidWord { hasInvalid = true }
            }
        }

        #expect(hasElim)
        #expect(hasFinal)
        #expect(hasSuper)
        #expect(hasSkip)
        #expect(hasTimeout)
        #expect(hasInvalid)
    }
}
