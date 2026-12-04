import HarfselKit

enum SyntheticBank {
    private static let vowels: [Character] = ["a", "e", "ı", "i", "o", "ö", "u", "ü"]
    private static let consonants: [Character] = [
        "b", "c", "ç", "d", "f", "g", "ğ", "h", "k", "l",
        "m", "n", "p", "r", "s", "ş", "t", "v", "y", "z"
    ]
    private static let starts: [Character] = [
        "a", "b", "c", "ç", "d", "e", "f", "g", "h", "i",
        "k", "l", "m", "n", "o", "ö", "p", "r", "s", "ş",
        "t", "u", "ü", "v", "y", "z"
    ]

    static func make(seed: UInt64 = 20260101) -> WordBank {
        var rng = SeededRandom(seed: seed)
        let a4 = generateWords(length: 4, count: 600, rng: &rng)
        let a5 = generateWords(length: 5, count: 600, rng: &rng)
        let a6 = generateWords(length: 6, count: 300, rng: &rng)
        let a7 = generateWords(length: 7, count: 200, rng: &rng)
        let l9 = generateWords(length: 9, count: 120, rng: &rng)
        let l10 = generateWords(length: 10, count: 120, rng: &rng)
        let l11 = generateWords(length: 11, count: 120, rng: &rng)

        return WordBank(lists: [
            .answer(4): a4,
            .valid(4): a4,
            .answer(5): a5,
            .valid(5): a5,
            .answer(6): a6,
            .valid(6): a6,
            .answer(7): a7,
            .valid(7): a7,
            .lock(9): l9,
            .lock(10): l10,
            .lock(11): l11
        ])
    }

    private static func generateWords(
        length: Int,
        count: Int,
        rng: inout SeededRandom
    ) -> [String] {
        var set: Set<String> = []
        var result: [String] = []
        result.reserveCapacity(count)

        while result.count < count {
            var chars: [Character] = []
            chars.reserveCapacity(length)
            let first = starts[rng.pick(count: starts.count)]
            chars.append(first)
            var wantVowel = !vowels.contains(first)
            for _ in 1..<length {
                if wantVowel {
                    chars.append(vowels[rng.pick(count: vowels.count)])
                } else {
                    chars.append(consonants[rng.pick(count: consonants.count)])
                }
                if rng.pick(count: 5) != 0 {
                    wantVowel.toggle()
                }
            }
            let word = String(chars)
            if set.insert(word).inserted {
                result.append(word)
            }
        }
        result.sort()
        return result
    }
}
