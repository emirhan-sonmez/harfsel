public enum LetterState: String, Codable, Sendable, Equatable, Hashable {
    case correct
    case present
    case absent
    case invalid

    var rank: Int {
        switch self {
        case .invalid: return 0
        case .absent: return 1
        case .present: return 2
        case .correct: return 3
        }
    }
}

public struct GuessRow: Codable, Sendable, Equatable, Hashable {
    public let word: String
    public let states: [LetterState]

    public var letters: [Character] {
        Array(word)
    }

    public init(word: String, states: [LetterState]) {
        self.word = word
        self.states = states
    }

    public init(letters: [Character], states: [LetterState]) {
        self.word = String(letters)
        self.states = states
    }
}

public enum Evaluator {
    public static func evaluate(guess: String, answer: String) -> [LetterState] {
        let guessChars = Array(guess)
        let answerChars = Array(answer)
        let count = guessChars.count
        guard count == answerChars.count else {
            return Array(repeating: .absent, count: count)
        }

        var result = Array(repeating: LetterState.absent, count: count)
        var remaining: [Character: Int] = [:]

        for i in 0..<count {
            if guessChars[i] == answerChars[i] {
                result[i] = .correct
            } else {
                remaining[answerChars[i], default: 0] += 1
            }
        }

        for i in 0..<count {
            if result[i] == .correct { continue }
            let ch = guessChars[i]
            if let available = remaining[ch], available > 0 {
                result[i] = .present
                remaining[ch] = available - 1
            }
        }

        return result
    }

    public static func keyboardStates(rows: [GuessRow]) -> [Character: LetterState] {
        var best: [Character: LetterState] = [:]
        for row in rows {
            for (ch, state) in zip(row.word, row.states) {
                if state == .invalid { continue }
                if let existing = best[ch], existing.rank >= state.rank {
                    continue
                }
                best[ch] = state
            }
        }
        return best
    }
}
