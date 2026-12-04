public enum GameMode: String, Codable, Sendable {
    case solo
    case match
}

public enum FinishReason: Codable, Sendable, Equatable, Hashable {
    case eliminated(stage: Int)
    case banked(step: Int)
    case finalFailed(step: Int)
    case superDeclined
    case superWon
    case superLost
    case matchComplete

    public var canonicalName: String {
        switch self {
        case .eliminated(let stage): return "eliminated:\(stage)"
        case .banked(let step): return "banked:\(step)"
        case .finalFailed(let step): return "finalFailed:\(step)"
        case .superDeclined: return "superDeclined"
        case .superWon: return "superWon"
        case .superLost: return "superLost"
        case .matchComplete: return "matchComplete"
        }
    }
}

public enum RunPhase: Codable, Sendable, Equatable, Hashable {
    case stage(Int)
    case lock(Int)
    case stageResult(Int, Bool)
    case stage3
    case finalLadder(Int)
    case finalChoice(Int)
    case superOffer
    case superWord
    case finished(FinishReason)

    public var canonicalName: String {
        switch self {
        case .stage(let index): return "stage:\(index)"
        case .lock(let index): return "lock:\(index)"
        case .stageResult(let index, let passed): return "stageResult:\(index):\(passed)"
        case .stage3: return "stage3"
        case .finalLadder(let step): return "finalLadder:\(step)"
        case .finalChoice(let step): return "finalChoice:\(step)"
        case .superOffer: return "superOffer"
        case .superWord: return "superWord"
        case .finished(let reason): return "finished:\(reason.canonicalName)"
        }
    }
}

public enum RunFeedback: Codable, Sendable, Equatable {
    case none
    case invalidWord
    case wrongLock
    case lockLockedOut
    case wordSolved(Int)
    case wordFailed(String)
    case wordSkipped(String)
    case lockSolved(Int)
    case lockFailed(String)
    case guessEvaluated
    case ignored
}

public struct WordPuzzleState: Codable, Sendable, Equatable {
    public let answer: String
    public let length: Int
    public let firstLetter: Character
    public let rows: [GuessRow]
    public let hintRow: [Character?]
    public let attemptsLeft: Int
    public let wordStartMs: Int
    public let wordTimeMs: Int
    public let wordDeadlineMs: Int?

    public init(
        answer: String,
        rows: [GuessRow] = [],
        hintRow: [Character?]? = nil,
        attemptsLeft: Int,
        wordStartMs: Int,
        wordTimeMs: Int,
        wordDeadlineMs: Int?
    ) {
        let chars = Array(answer)
        precondition(!chars.isEmpty)
        self.answer = answer
        self.length = chars.count
        self.firstLetter = chars[0]
        self.rows = rows
        if let hintRow {
            self.hintRow = hintRow
        } else {
            var initial = Array<Character?>(repeating: nil, count: chars.count)
            initial[0] = chars[0]
            self.hintRow = initial
        }
        self.attemptsLeft = attemptsLeft
        self.wordStartMs = wordStartMs
        self.wordTimeMs = wordTimeMs
        self.wordDeadlineMs = wordDeadlineMs
    }

    private enum CodingKeys: String, CodingKey {
        case answer
        case length
        case firstLetter
        case rows
        case hintRow
        case attemptsLeft
        case wordStartMs
        case wordTimeMs
        case wordDeadlineMs
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.answer = try container.decode(String.self, forKey: .answer)
        self.length = try container.decode(Int.self, forKey: .length)
        let firstString = try container.decode(String.self, forKey: .firstLetter)
        guard let firstChar = firstString.first, firstString.count == 1 else {
            throw DecodingError.dataCorruptedError(
                forKey: .firstLetter,
                in: container,
                debugDescription: "Expected single character"
            )
        }
        self.firstLetter = firstChar
        self.rows = try container.decode([GuessRow].self, forKey: .rows)
        let hintStrings = try container.decode([String?].self, forKey: .hintRow)
        self.hintRow = hintStrings.map { $0?.first }
        self.attemptsLeft = try container.decode(Int.self, forKey: .attemptsLeft)
        self.wordStartMs = try container.decode(Int.self, forKey: .wordStartMs)
        self.wordTimeMs = try container.decode(Int.self, forKey: .wordTimeMs)
        self.wordDeadlineMs = try container.decodeIfPresent(Int.self, forKey: .wordDeadlineMs)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(answer, forKey: .answer)
        try container.encode(length, forKey: .length)
        try container.encode(String(firstLetter), forKey: .firstLetter)
        try container.encode(rows, forKey: .rows)
        let hintStrings = hintRow.map { $0.map(String.init) }
        try container.encode(hintStrings, forKey: .hintRow)
        try container.encode(attemptsLeft, forKey: .attemptsLeft)
        try container.encode(wordStartMs, forKey: .wordStartMs)
        try container.encode(wordTimeMs, forKey: .wordTimeMs)
        try container.encodeIfPresent(wordDeadlineMs, forKey: .wordDeadlineMs)
    }
}

public struct LockWordState: Codable, Sendable, Equatable {
    public let answer: String
    public let length: Int
    public let maxValue: Int
    public let startTimeMs: Int
    public let revealOrder: [Int]
    public let revealedPositions: [Int]
    public let currentValue: Int
    public let lockoutUntilMs: Int?
    public let clockMs: Int
    public let syncMs: Int
    public let holdUntilMs: Int
    public let pausedMs: Int

    public var revealedLetters: [Character?] {
        let chars = Array(answer)
        var result = Array<Character?>(repeating: nil, count: length)
        for pos in revealedPositions where pos >= 0 && pos < chars.count {
            result[pos] = chars[pos]
        }
        return result
    }

    public init(
        answer: String,
        maxValue: Int,
        startTimeMs: Int,
        revealOrder: [Int],
        revealedPositions: [Int] = [],
        currentValue: Int,
        lockoutUntilMs: Int? = nil,
        clockMs: Int = 0,
        syncMs: Int? = nil,
        holdUntilMs: Int = 0,
        pausedMs: Int = 0
    ) {
        self.answer = answer
        self.length = answer.count
        self.maxValue = maxValue
        self.startTimeMs = startTimeMs
        self.revealOrder = revealOrder
        self.revealedPositions = revealedPositions
        self.currentValue = currentValue
        self.lockoutUntilMs = lockoutUntilMs
        self.clockMs = clockMs
        self.syncMs = syncMs ?? startTimeMs
        self.holdUntilMs = holdUntilMs
        self.pausedMs = pausedMs
    }

    public func with(
        revealedPositions: [Int]? = nil,
        currentValue: Int? = nil,
        lockoutUntilMs: Int? = nil,
        clockMs: Int? = nil,
        syncMs: Int? = nil,
        holdUntilMs: Int? = nil,
        pausedMs: Int? = nil
    ) -> LockWordState {
        LockWordState(
            answer: answer,
            maxValue: maxValue,
            startTimeMs: startTimeMs,
            revealOrder: revealOrder,
            revealedPositions: revealedPositions ?? self.revealedPositions,
            currentValue: currentValue ?? self.currentValue,
            lockoutUntilMs: lockoutUntilMs ?? self.lockoutUntilMs,
            clockMs: clockMs ?? self.clockMs,
            syncMs: syncMs ?? self.syncMs,
            holdUntilMs: holdUntilMs ?? self.holdUntilMs,
            pausedMs: pausedMs ?? self.pausedMs
        )
    }
}

public struct RunState: Codable, Sendable, Equatable {
    public let phase: RunPhase
    public let seed: UInt64
    public let rng: SeededRandom
    public let wordIndex: Int
    public let puzzle: WordPuzzleState?
    public let lock: LockWordState?
    public let stageScores: [Int]
    public let kasa: Int
    public let finalLevel: Int
    public let finalScore: Int
    public let usedWords: [String]
    public let deadlineMs: Int?
    public let finalLadderRemainingMs: Int
    public let lastEventTimeMs: Int
    public let acceptedEvents: Int
    public let lastFeedback: RunFeedback
    public let mode: GameMode

    public init(
        phase: RunPhase,
        seed: UInt64,
        rng: SeededRandom,
        wordIndex: Int,
        puzzle: WordPuzzleState?,
        lock: LockWordState?,
        stageScores: [Int],
        kasa: Int,
        finalLevel: Int,
        finalScore: Int,
        usedWords: [String],
        deadlineMs: Int?,
        finalLadderRemainingMs: Int,
        lastEventTimeMs: Int,
        acceptedEvents: Int,
        lastFeedback: RunFeedback,
        mode: GameMode = .solo
    ) {
        self.phase = phase
        self.seed = seed
        self.rng = rng
        self.wordIndex = wordIndex
        self.puzzle = puzzle
        self.lock = lock
        self.stageScores = stageScores
        self.kasa = kasa
        self.finalLevel = finalLevel
        self.finalScore = finalScore
        self.usedWords = usedWords
        self.deadlineMs = deadlineMs
        self.finalLadderRemainingMs = finalLadderRemainingMs
        self.lastEventTimeMs = lastEventTimeMs
        self.acceptedEvents = acceptedEvents
        self.lastFeedback = lastFeedback
        self.mode = mode
    }
}
