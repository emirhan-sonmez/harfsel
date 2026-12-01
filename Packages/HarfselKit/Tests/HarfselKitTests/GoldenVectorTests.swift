import Foundation
import Testing
@testable import HarfselKit

private struct GoldenExpect: Codable, Equatable {
    let phase: String
    let kasa: Int
    let finalScore: Int
    let stageScores: [Int]
}

private struct GoldenVector: Codable, Equatable {
    let bank: [String: [String]]
    let log: RunLog
    let expect: GoldenExpect
}

@Suite struct GoldenVectorTests {
    private static func vectorsDirectory() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("docs/vectors")
    }

    private static func vectorBank() -> WordBank {
        WordBank(lists: [
            .answer(4): [
                "ağaç", "anne", "baba", "çatı", "elma", "gemi",
                "hava", "ışık", "iğne", "kale", "kedi", "masa",
                "mavi", "okul", "para", "saat", "şaka", "taze"
            ],
            .valid(4): [
                "ağaç", "anne", "baba", "çatı", "elma", "gemi",
                "hava", "ışık", "iğne", "kale", "kasa", "kedi",
                "masa", "mavi", "okul", "para", "saat", "şaka", "taze"
            ],
            .answer(5): [
                "anane", "bahçe", "çanta", "deniz", "ekmek", "fırın",
                "güneş", "haber", "ırmak", "insan", "kalem", "kitap",
                "limon", "masal", "nehir", "orman", "pazar", "sabah"
            ],
            .valid(5): [
                "anane", "bahçe", "bilet", "çanta", "deniz", "ekmek",
                "fırın", "güneş", "haber", "ırmak", "insan", "kader",
                "kalem", "kekek", "kitap", "limon", "masal", "nehir",
                "orman", "pazar", "sabah"
            ],
            .answer(6): [
                "bardak", "defter", "fındık", "gözlük", "hayvan", "makine"
            ],
            .valid(6): [
                "bardak", "defter", "fındık", "gözlük", "hayvan", "makine"
            ],
            .answer(7): [
                "arkadaş", "bilgili", "çalışma", "düşünce", "gelecek", "merhaba", "öğrenci", "pencere"
            ],
            .valid(7): [
                "arkadaş", "bilgili", "çalışma", "düşünce", "gelecek", "merhaba", "öğrenci", "pencere"
            ],
            .lock(9): [
                "başlangıç", "karadeniz", "kütüphane"
            ],
            .lock(10): [
                "bilgisayar", "cumhuriyet", "üniversite"
            ],
            .lock(11): [
                "çalışkanlık", "haberleşmek", "kütüphaneci", "öğretmenlik"
            ]
        ])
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

    private static func recordPassVector(bank: WordBank) -> GoldenVector {
        let seed: UInt64 = 1001
        var state = RunEngine.start(seed: seed, bank: bank)
        var recorder = RunRecorder(seed: seed, listsHash: bank.listsHash, startTimeMs: 0)
        state = RunEngine.reduce(state, .start(t: 0), bank: bank)
        var t = 0

        func apply(_ event: RunEvent) {
            recorder = recorder.appending(event)
            state = RunEngine.reduce(state, event, bank: bank)
            t = event.t
        }

        for i in 0..<5 {
            let answer = state.puzzle!.answer
            if i == 0 {
                let wrong = bank.answers(length: 4).first { $0 != answer }!
                apply(.guess(t: t + 3_000, wrong))
            }
            apply(.guess(t: t + 4_000, answer))
        }
        apply(.lockTick(t: t + 1_500))
        apply(.lockGuess(t: t + 2_000, state.lock!.answer))
        apply(.continue(t: t + 500))

        for i in 0..<5 {
            let answer = state.puzzle!.answer
            if i == 1 {
                let wrong = bank.answers(length: 5).first { $0 != answer }!
                apply(.guess(t: t + 5_000, wrong))
            }
            apply(.guess(t: t + 6_000, answer))
        }
        apply(.lockTick(t: t + 3_000))
        apply(.lockGuess(t: t + 3_500, state.lock!.answer))
        apply(.continue(t: t + 500))

        apply(.guess(t: t + 4_000, state.puzzle!.answer))
        apply(.skip(t: t + 3_000))
        apply(.guess(t: t + 5_000, state.puzzle!.answer))
        apply(.timeout(t: state.deadlineMs!))
        apply(.continue(t: t + 500))

        apply(.guess(t: t + 8_000, state.puzzle!.answer))
        apply(.continue(t: t + 1_000))
        apply(.guess(t: t + 9_000, state.puzzle!.answer))
        apply(.bank(t: t + 1_000))

        return GoldenVector(
            bank: serializeBank(bank),
            log: recorder.buildLog(score: state.finalScore),
            expect: GoldenExpect(
                phase: state.phase.canonicalName,
                kasa: state.kasa,
                finalScore: state.finalScore,
                stageScores: state.stageScores
            )
        )
    }

    private static func recordElimVector(bank: WordBank) -> GoldenVector {
        let seed: UInt64 = 2002
        var state = RunEngine.start(seed: seed, bank: bank)
        var recorder = RunRecorder(seed: seed, listsHash: bank.listsHash, startTimeMs: 0)
        state = RunEngine.reduce(state, .start(t: 0), bank: bank)
        var t = 0

        func apply(_ event: RunEvent) {
            recorder = recorder.appending(event)
            state = RunEngine.reduce(state, event, bank: bank)
            t = event.t
        }

        apply(.guess(t: 2_000, "zzzz"))
        apply(.guess(t: 6_000, state.puzzle!.answer))
        apply(.timeout(t: state.deadlineMs!))
        let wrong4 = bank.answers(length: 4).first { $0 != state.puzzle!.answer }!
        for _ in 0..<5 {
            apply(.guess(t: t + 2_000, wrong4))
        }
        apply(.timeout(t: state.deadlineMs!))
        apply(.timeout(t: state.deadlineMs!))

        let wrongLock = String(repeating: "a", count: state.lock!.length)
        apply(.lockGuess(t: t + 1_000, wrongLock))
        apply(.lockTick(t: t + 2_500))
        apply(.timeout(t: state.deadlineMs!))
        apply(.continue(t: t + 500))

        return GoldenVector(
            bank: serializeBank(bank),
            log: recorder.buildLog(score: state.finalScore),
            expect: GoldenExpect(
                phase: state.phase.canonicalName,
                kasa: state.kasa,
                finalScore: state.finalScore,
                stageScores: state.stageScores
            )
        )
    }

    private static func recordFinalSuperVector(bank: WordBank) -> GoldenVector {
        let seed: UInt64 = 3003
        var state = RunEngine.start(seed: seed, bank: bank)
        var recorder = RunRecorder(seed: seed, listsHash: bank.listsHash, startTimeMs: 0)
        state = RunEngine.reduce(state, .start(t: 0), bank: bank)
        var t = 0

        func apply(_ event: RunEvent) {
            recorder = recorder.appending(event)
            state = RunEngine.reduce(state, event, bank: bank)
            t = event.t
        }

        for _ in 0..<5 {
            apply(.guess(t: t + 3_500, state.puzzle!.answer))
        }
        apply(.lockGuess(t: t + 1_200, state.lock!.answer))
        apply(.continue(t: t + 500))

        for _ in 0..<5 {
            apply(.guess(t: t + 4_500, state.puzzle!.answer))
        }
        apply(.lockGuess(t: t + 1_600, state.lock!.answer))
        apply(.continue(t: t + 500))

        for _ in 0..<3 {
            apply(.guess(t: t + 5_000, state.puzzle!.answer))
        }
        apply(.timeout(t: state.deadlineMs!))
        apply(.continue(t: t + 500))

        apply(.guess(t: t + 6_000, state.puzzle!.answer))
        apply(.continue(t: t + 1_000))
        apply(.guess(t: t + 7_000, state.puzzle!.answer))
        apply(.continue(t: t + 1_000))
        apply(.guess(t: t + 8_000, state.puzzle!.answer))
        apply(.superAccept(t: t + 1_000))
        apply(.guess(t: t + 12_000, state.puzzle!.answer))

        return GoldenVector(
            bank: serializeBank(bank),
            log: recorder.buildLog(score: state.finalScore),
            expect: GoldenExpect(
                phase: state.phase.canonicalName,
                kasa: state.kasa,
                finalScore: state.finalScore,
                stageScores: state.stageScores
            )
        )
    }

    @Test func goldenVectorsMatchReplay() throws {
        let dir = Self.vectorsDirectory()
        let writeMode = ProcessInfo.processInfo.environment["HARFSEL_WRITE_VECTORS"] == "1"

        if writeMode {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let bank = Self.vectorBank()
            let vectors: [(String, GoldenVector)] = [
                ("run-pass.json", Self.recordPassVector(bank: bank)),
                ("run-elim.json", Self.recordElimVector(bank: bank)),
                ("run-final-super.json", Self.recordFinalSuperVector(bank: bank))
            ]
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            for (name, vector) in vectors {
                let data = try encoder.encode(vector)
                try data.write(to: dir.appendingPathComponent(name))
            }
        }

        let files = ["run-pass.json", "run-elim.json", "run-final-super.json"]
        for name in files {
            let url = dir.appendingPathComponent(name)
            let data = try Data(contentsOf: url)
            let vector = try JSONDecoder().decode(GoldenVector.self, from: data)
            let bank = Self.deserializeBank(vector.bank)
            #expect(vector.log.lists == bank.listsHash)

            let replayed = try RunReplayer.replay(log: vector.log, bank: bank)
            #expect(replayed.phase.canonicalName == vector.expect.phase)
            #expect(replayed.kasa == vector.expect.kasa)
            #expect(replayed.finalScore == vector.expect.finalScore)
            #expect(replayed.stageScores == vector.expect.stageScores)
            #expect(replayed.finalScore == vector.log.score)
        }
    }
}
