import Foundation

struct NicknamePolicy: Sendable {
    private static let allowedScalars: Set<Unicode.Scalar> = Set(
        "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyzÇĞİÖŞÜçğıöşü _"
            .precomposedStringWithCanonicalMapping.unicodeScalars
    )
    private static let foldMap: [Unicode.Scalar: Unicode.Scalar] = [
        "ç": "c", "ğ": "g", "ı": "i", "ö": "o", "ş": "s", "ü": "u",
        "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t",
        "@": "a", "$": "s"
    ]

    private let denied: [String]?

    init() {
        if let url = Bundle.main.url(forResource: "nickname-deny", withExtension: "txt"),
           let content = try? String(contentsOf: url, encoding: .utf8) {
            let terms = Set(
                content.split(whereSeparator: \.isNewline)
                    .map(String.init)
                    .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !$0.hasPrefix("#") }
                    .map(Self.fold)
                    .filter { !$0.isEmpty }
            )
            denied = terms.sorted()
        } else {
            denied = nil
        }
    }

    static func clean(_ nickname: String) -> String {
        nickname.precomposedStringWithCanonicalMapping
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    func error(for nickname: String) -> String? {
        let text = Self.clean(nickname)
        guard (3...16).contains(text.unicodeScalars.count) else { return "Takma adın 3–16 karakter olmalı." }
        guard text.unicodeScalars.allSatisfy({ Self.allowedScalars.contains($0) }) else {
            return "Yalnızca harf, rakam, boşluk ve alt çizgi kullan."
        }
        guard let denied, !denied.isEmpty else { return "Takma ad kontrolü şu anda kullanılamıyor." }
        let folded = Self.fold(text)
        guard !denied.contains(where: { folded.contains($0) }) else {
            return "Bu takma ad kullanılamıyor. Başka bir ad seç."
        }
        return nil
    }

    static func fold(_ text: String) -> String {
        var pre = String.UnicodeScalarView()
        for scalar in text.precomposedStringWithCanonicalMapping.unicodeScalars {
            if scalar == "I" { pre.append("ı") }
            else if scalar == "İ" { pre.append("i") }
            else { pre.append(scalar) }
        }
        var result = String.UnicodeScalarView()
        for scalar in String(pre).lowercased().unicodeScalars {
            let mapped = foldMap[scalar] ?? scalar
            if mapped.value >= 0x61 && mapped.value <= 0x7A {
                result.append(mapped)
            }
        }
        return String(result)
    }
}
