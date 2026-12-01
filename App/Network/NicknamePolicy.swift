import Foundation
import HarfselKit

struct NicknamePolicy: Sendable {
    private let denied: [String]?

    init() {
        if let url = Bundle.main.url(forResource: "nickname-deny", withExtension: "txt"),
           let content = try? String(contentsOf: url, encoding: .utf8) {
            denied = content.split(whereSeparator: \.isNewline)
                .map { Self.fold(String($0)) }.filter { !$0.isEmpty }
        } else {
            denied = nil
        }
    }

    func error(for nickname: String) -> String? {
        let text = nickname.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard (3...16).contains(text.count) else { return "Takma adın 3–16 karakter olmalı." }
        let allowed = CharacterSet.letters.union(.decimalDigits).union(CharacterSet(charactersIn: " _"))
        guard text.unicodeScalars.allSatisfy({ allowed.contains($0) }),
              text.unicodeScalars.contains(where: { CharacterSet.alphanumerics.contains($0) }) else {
            return "Yalnızca harf, rakam, boşluk ve alt çizgi kullan."
        }
        guard let denied, !denied.isEmpty else { return "Takma ad kontrolü şu anda kullanılamıyor." }
        let folded = Self.fold(text)
        guard !denied.contains(where: { folded.contains($0) }) else {
            return "Bu takma ad kullanılamıyor. Başka bir ad seç."
        }
        return nil
    }

    private static func fold(_ text: String) -> String {
        let substitutions: [Character: String] = ["ı": "i", "ç": "c", "ğ": "g", "ö": "o", "ş": "s", "ü": "u"]
        return TurkishText.normalize(text).map { substitutions[$0] ?? String($0) }.joined()
    }
}
