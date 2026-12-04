import Foundation
import Testing
@testable import HarfselKit

@Suite struct CorePrimitivesTests {
    @Test func turkishAlphabetHas29Letters() {
        #expect(TurkishText.alphabet.count == 29)
        #expect(TurkishText.alphabet.first == "a")
        #expect(TurkishText.alphabet.last == "z")
    }

    @Test func turkishCasingAndNormalization() {
        #expect(TurkishText.normalize("İSTANBUL") == "istanbul")
        #expect(TurkishText.normalize("IĞDIR") == "ığdır")
        #expect(TurkishText.normalize("İiIı") == "iiıı")
        #expect(TurkishText.normalize("Âlem Îman Ûfuk") == "alemimanufuk")
        #expect(TurkishText.normalize("âîûÂÎÛ") == "aiuaiu")
        #expect(TurkishText.normalize("Çiçek-123! Ördek, Şehir.") == "çiçekördekşehir")
        #expect(TurkishText.normalize("I\u{0307}stanbul") == "istanbul")
        #expect(TurkishText.normalize("i\u{0307}ncir") == "incir")

        #expect(TurkishText.display("istanbul") == "İSTANBUL")
        #expect(TurkishText.display("ığdır") == "IĞDIR")
        #expect(TurkishText.display("çiçek ğöşü") == "ÇİÇEK ĞÖŞÜ")
        #expect(TurkishText.display("iiıı") == "İİII")

        #expect(TurkishText.isWord("kalem"))
        #expect(TurkishText.isWord("ışıkğöşüç"))
        #expect(!TurkishText.isWord(""))
        #expect(!TurkishText.isWord("KALEM"))
        #expect(!TurkishText.isWord("kal em"))
        #expect(!TurkishText.isWord("kalem1"))
        #expect(!TurkishText.isWord("c\u{0327}ay"))
    }

    @Test func evaluatorHandlesDuplicatesCorrectly() {
        #expect(
            Evaluator.evaluate(guess: "kekek", answer: "kalem")
                == [.correct, .absent, .absent, .correct, .absent]
        )
        #expect(
            Evaluator.evaluate(guess: "aaaaa", answer: "anane")
                == [.correct, .absent, .correct, .absent, .absent]
        )
        #expect(
            Evaluator.evaluate(guess: "naaan", answer: "anane")
                == [.present, .present, .correct, .absent, .present]
        )
        #expect(
            Evaluator.evaluate(guess: "anane", answer: "anane")
                == [.correct, .correct, .correct, .correct, .correct]
        )
        #expect(
            Evaluator.evaluate(guess: "bbbbb", answer: "anane")
                == [.absent, .absent, .absent, .absent, .absent]
        )
    }

    @Test func keyboardStatesKeepBestPrecedenceAndIgnoreInvalid() {
        let rows = [
            GuessRow(word: "zzzzz", states: [.invalid, .invalid, .invalid, .invalid, .invalid]),
            GuessRow(word: "kekek", states: [.correct, .present, .absent, .absent, .absent]),
            GuessRow(word: "kader", states: [.correct, .absent, .absent, .correct, .absent]),
            GuessRow(word: "kaqwx", states: [.invalid, .invalid, .invalid, .invalid, .invalid])
        ]
        let kb = Evaluator.keyboardStates(rows: rows)
        #expect(kb["k"] == .correct)
        #expect(kb["e"] == .correct)
        #expect(kb["a"] == .absent)
        #expect(kb["d"] == .absent)
        #expect(kb["r"] == .absent)
        #expect(kb["z"] == nil)
        #expect(kb["q"] == nil)
        #expect(kb["w"] == nil)
        #expect(kb["x"] == nil)
    }

    @Test func seededRandomIsDeterministicAndPermutes() {
        var r1 = SeededRandom(seed: 12345)
        var r2 = SeededRandom(seed: 12345)
        for _ in 0..<20 {
            #expect(r1.next() == r2.next())
        }
        let perm = r1.permutation(10)
        #expect(perm.count == 10)
        #expect(Set(perm) == Set(0..<10))
        #expect(perm == r2.permutation(10))
    }

    @Test func sha256MatchesStandardVector() {
        let digest = SHA256.digestHex(Array("abc".utf8))
        #expect(digest == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @Test func wordBankBundledLoadsRealListsAndDirectoryMatchesMemoryHash() throws {
        let bundled = try WordBank.bundled()
        #expect(bundled.listsHash.count == 12)
        for length in 4...7 {
            let answers = bundled.answers(length: length)
            #expect(answers.count >= 300)
            #expect(answers.allSatisfy { bundled.isValidGuess($0, length: length) })
        }
        for length in 9...12 {
            #expect(bundled.lock(length: length).count >= 100)
        }

        let bank = TestFixtures.makeBank()
        #expect(bank.listsHash.count == 12)
        #expect(bank.isValidGuess("kale", length: 4))
        #expect(bank.isValidGuess("kasa", length: 4))
        #expect(!bank.isValidGuess("zzzz", length: 4))
        #expect(!bank.isValidGuess("kalem", length: 4))

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("harfsel-bank-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        for (kind, words) in bank.lists {
            let content = words.joined(separator: "\n") + "\n"
            try content.write(
                to: tempDir.appendingPathComponent(kind.filename),
                atomically: true,
                encoding: .utf8
            )
        }
        let loaded = try WordBank.load(fromDirectory: tempDir)
        #expect(loaded.listsHash == bank.listsHash)
        #expect(loaded.answers(length: 4) == bank.answers(length: 4))
        #expect(loaded.lock(length: 10) == bank.lock(length: 10))
    }

    @Test func scoringTableValuesAndHalfUpRounding() {
        #expect(Scoring.roundHalfUp(numerator: 1, denominator: 2) == 1)
        #expect(Scoring.roundHalfUp(numerator: 3, denominator: 2) == 2)
        #expect(Scoring.roundHalfUp(numerator: 1, denominator: 4) == 0)
        #expect(Scoring.roundHalfUp(numerator: 2, denominator: 4) == 1)

        #expect(Scoring.wordScore(length: 4, attempt: 1, remainingMs: 45_000, wordTimeMs: 45_000) == 200)
        #expect(Scoring.wordScore(length: 4, attempt: 1, remainingMs: 0, wordTimeMs: 45_000) == 160)
        #expect(Scoring.wordScore(length: 4, attempt: 2, remainingMs: 22_500, wordTimeMs: 45_000) == 165)
        #expect(Scoring.wordScore(length: 4, attempt: 5, remainingMs: 0, wordTimeMs: 45_000) == 100)

        #expect(Scoring.stage3Score(length: 5, attempt: 1) == 240)
        #expect(Scoring.stage3Score(length: 5, attempt: 2) == 218)
        #expect(Scoring.stage3Score(length: 5, attempt: 3) == 195)
        #expect(Scoring.stage3Score(length: 5, attempt: 4) == 173)
        #expect(Scoring.stage3Score(length: 5, attempt: 5) == 150)

        #expect(Scoring.wordScore(length: 5, attempt: 2, remainingMs: 30_000, wordTimeMs: 60_000) == 248)
        #expect(Scoring.wordScore(length: 5, attempt: 1, remainingMs: 60_000, wordTimeMs: 60_000) == 300)

        #expect(Scoring.lockValue(maxValue: 300, length: 10, revealed: 0) == 300)
        #expect(Scoring.lockValue(maxValue: 300, length: 10, revealed: 1) == 270)
        #expect(Scoring.lockValue(maxValue: 300, length: 10, revealed: 2) == 240)
        #expect(Scoring.lockValue(maxValue: 300, length: 10, revealed: 10) == 0)
        #expect(Scoring.lockValue(maxValue: 300, length: 9, revealed: 1) == 267)

        #expect(Scoring.finalLevelScore(kasa: 1001, level: 0) == 0)
        #expect(Scoring.finalLevelScore(kasa: 1001, level: 1) == 501)
        #expect(Scoring.finalLevelScore(kasa: 1001, level: 2) == 1001)
        #expect(Scoring.finalLevelScore(kasa: 1001, level: 3) == 2002)
        #expect(Scoring.finalFailScore(kasa: 1001, failedStep: 0) == 250)
        #expect(Scoring.finalFailScore(kasa: 1002, failedStep: 0) == 251)
        #expect(Scoring.finalFailScore(kasa: 1001, failedStep: 1) == 251)
        #expect(Scoring.finalFailScore(kasa: 1001, failedStep: 2) == 501)
        #expect(Scoring.superScore(currentScore: 2002, solved: true) == 4004)
        #expect(Scoring.superScore(currentScore: 2002, solved: false) == 1001)
    }
}
