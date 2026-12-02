import Foundation
import HarfselKit

enum LockClues {
    static let dictionary: [String: String] = {
        guard let url = Bundle.main.url(forResource: "lock-clues", withExtension: "tsv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        var clues: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let fields = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
            guard fields.count == 2 else { continue }
            let word = TurkishText.normalize(String(fields[0]))
            let clue = fields[1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !word.isEmpty, !clue.isEmpty else { continue }
            clues[word] = clue
        }
        return clues
    }()

    static func clue(for word: String, demo: Bool) -> String {
        if demo, let clue = demoClues[word] { return clue }
        return dictionary[TurkishText.normalize(word)] ?? "Açılan harflerden kelimeyi bul."
    }

    private static let demoClues = [
        "gökkuşağı": "Yağmurdan sonra gökyüzünde beliren renkli yay.",
        "bilgisayar": "Bilgileri işleyen, ekranı ve klavyesi olan cihaz.",
        "kahverengi": "Kahvenin ve toprağın ortak rengi.",
        "kütüphaneci": "Kitapların arasında okurlara yol gösteren kişi."
    ]
}
