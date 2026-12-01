public enum TurkishText {
    public static let alphabet: [Character] = [
        "a", "b", "c", "ç", "d", "e", "f", "g", "ğ", "h",
        "ı", "i", "j", "k", "l", "m", "n", "o", "ö", "p",
        "r", "s", "ş", "t", "u", "ü", "v", "y", "z"
    ]

    private static let alphabetScalars: Set<Unicode.Scalar> = Set(
        alphabet.compactMap { $0.unicodeScalars.first }
    )

    private static let normalizeMap: [Character: Character] = [
        "a": "a", "A": "a", "â": "a", "Â": "a",
        "b": "b", "B": "b",
        "c": "c", "C": "c",
        "ç": "ç", "Ç": "ç",
        "d": "d", "D": "d",
        "e": "e", "E": "e",
        "f": "f", "F": "f",
        "g": "g", "G": "g",
        "ğ": "ğ", "Ğ": "ğ",
        "h": "h", "H": "h",
        "ı": "ı", "I": "ı",
        "i": "i", "İ": "i", "î": "i", "Î": "i", "i\u{0307}": "i",
        "j": "j", "J": "j",
        "k": "k", "K": "k",
        "l": "l", "L": "l",
        "m": "m", "M": "m",
        "n": "n", "N": "n",
        "o": "o", "O": "o",
        "ö": "ö", "Ö": "ö",
        "p": "p", "P": "p",
        "r": "r", "R": "r",
        "s": "s", "S": "s",
        "ş": "ş", "Ş": "ş",
        "t": "t", "T": "t",
        "u": "u", "U": "u", "û": "u", "Û": "u",
        "ü": "ü", "Ü": "ü",
        "v": "v", "V": "v",
        "y": "y", "Y": "y",
        "z": "z", "Z": "z"
    ]

    private static let displayMap: [Character: Character] = [
        "a": "A", "â": "Â",
        "b": "B",
        "c": "C",
        "ç": "Ç",
        "d": "D",
        "e": "E",
        "f": "F",
        "g": "G",
        "ğ": "Ğ",
        "h": "H",
        "ı": "I",
        "i": "İ", "î": "Î", "i\u{0307}": "İ",
        "j": "J",
        "k": "K",
        "l": "L",
        "m": "M",
        "n": "N",
        "o": "O",
        "ö": "Ö",
        "p": "P",
        "r": "R",
        "s": "S",
        "ş": "Ş",
        "t": "T",
        "u": "U", "û": "Û",
        "ü": "Ü",
        "v": "V",
        "y": "Y",
        "z": "Z"
    ]

    public static func normalize(_ s: String) -> String {
        var result = ""
        result.reserveCapacity(s.count)
        for ch in s {
            if let mapped = normalizeMap[ch] {
                result.append(mapped)
            }
        }
        return result
    }

    public static func display(_ s: String) -> String {
        var result = ""
        result.reserveCapacity(s.count)
        for ch in s {
            if let mapped = displayMap[ch] {
                result.append(mapped)
            } else {
                result.append(ch)
            }
        }
        return result
    }

    public static func isWord(_ s: String) -> Bool {
        guard !s.isEmpty else { return false }
        for scalar in s.unicodeScalars {
            if !alphabetScalars.contains(scalar) {
                return false
            }
        }
        return true
    }
}
