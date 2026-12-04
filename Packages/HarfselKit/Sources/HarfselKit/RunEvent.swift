public struct RunEvent: Codable, Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case start
        case guess(String)
        case timeout
        case skip
        case bank
        case `continue`
        case superAccept
        case superDecline
        case lockGuess(String)
        case lockTick
        case lockHold
    }

    public let t: Int
    public let kind: Kind

    public init(t: Int, kind: Kind) {
        self.t = t
        self.kind = kind
    }

    public static func start(t: Int) -> RunEvent {
        RunEvent(t: t, kind: .start)
    }

    public static func guess(t: Int, _ text: String) -> RunEvent {
        RunEvent(t: t, kind: .guess(text))
    }

    public static func timeout(t: Int) -> RunEvent {
        RunEvent(t: t, kind: .timeout)
    }

    public static func skip(t: Int) -> RunEvent {
        RunEvent(t: t, kind: .skip)
    }

    public static func bank(t: Int) -> RunEvent {
        RunEvent(t: t, kind: .bank)
    }

    public static func `continue`(t: Int) -> RunEvent {
        RunEvent(t: t, kind: .continue)
    }

    public static func superAccept(t: Int) -> RunEvent {
        RunEvent(t: t, kind: .superAccept)
    }

    public static func superDecline(t: Int) -> RunEvent {
        RunEvent(t: t, kind: .superDecline)
    }

    public static func lockGuess(t: Int, _ text: String) -> RunEvent {
        RunEvent(t: t, kind: .lockGuess(text))
    }

    public static func lockTick(t: Int) -> RunEvent {
        RunEvent(t: t, kind: .lockTick)
    }

    public static func lockHold(t: Int) -> RunEvent {
        RunEvent(t: t, kind: .lockHold)
    }

    private enum CodingKeys: String, CodingKey {
        case t
        case e
        case s
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let t = try container.decode(Int.self, forKey: .t)
        let e = try container.decode(String.self, forKey: .e)
        let kind: Kind
        switch e {
        case "start":
            kind = .start
        case "guess":
            let text = try container.decode(String.self, forKey: .s)
            kind = .guess(text)
        case "timeout":
            kind = .timeout
        case "skip":
            kind = .skip
        case "bank":
            kind = .bank
        case "continue":
            kind = .continue
        case "superAccept":
            kind = .superAccept
        case "superDecline":
            kind = .superDecline
        case "lockGuess":
            let text = try container.decode(String.self, forKey: .s)
            kind = .lockGuess(text)
        case "lockTick":
            kind = .lockTick
        case "lockHold":
            kind = .lockHold
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .e,
                in: container,
                debugDescription: "Unknown event kind: \(e)"
            )
        }
        self.t = t
        self.kind = kind
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(t, forKey: .t)
        switch kind {
        case .start:
            try container.encode("start", forKey: .e)
        case .guess(let text):
            try container.encode("guess", forKey: .e)
            try container.encode(text, forKey: .s)
        case .timeout:
            try container.encode("timeout", forKey: .e)
        case .skip:
            try container.encode("skip", forKey: .e)
        case .bank:
            try container.encode("bank", forKey: .e)
        case .continue:
            try container.encode("continue", forKey: .e)
        case .superAccept:
            try container.encode("superAccept", forKey: .e)
        case .superDecline:
            try container.encode("superDecline", forKey: .e)
        case .lockGuess(let text):
            try container.encode("lockGuess", forKey: .e)
            try container.encode(text, forKey: .s)
        case .lockTick:
            try container.encode("lockTick", forKey: .e)
        case .lockHold:
            try container.encode("lockHold", forKey: .e)
        }
    }
}

public struct RunLog: Codable, Sendable, Equatable {
    public static let currentVersion = 3

    public let v: Int
    public let lists: String
    public let seed: UInt64
    public let events: [RunEvent]
    public let score: Int
    public let mode: GameMode

    public init(
        v: Int = RunLog.currentVersion,
        lists: String,
        seed: UInt64,
        events: [RunEvent],
        score: Int,
        mode: GameMode = .solo
    ) {
        self.v = v
        self.lists = lists
        self.seed = seed
        self.events = events
        self.score = score
        self.mode = mode
    }

    private enum CodingKeys: String, CodingKey {
        case v
        case lists
        case seed
        case events
        case score
        case m
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.v = try container.decode(Int.self, forKey: .v)
        self.lists = try container.decode(String.self, forKey: .lists)
        let seedString = try container.decode(String.self, forKey: .seed)
        guard let parsedSeed = UInt64(seedString) else {
            throw DecodingError.dataCorruptedError(
                forKey: .seed,
                in: container,
                debugDescription: "Invalid UInt64 decimal string: \(seedString)"
            )
        }
        self.seed = parsedSeed
        self.events = try container.decode([RunEvent].self, forKey: .events)
        self.score = try container.decode(Int.self, forKey: .score)
        self.mode = try container.decodeIfPresent(GameMode.self, forKey: .m) ?? .solo
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(v, forKey: .v)
        try container.encode(lists, forKey: .lists)
        try container.encode(String(seed), forKey: .seed)
        try container.encode(events, forKey: .events)
        try container.encode(score, forKey: .score)
        if mode != .solo {
            try container.encode(mode, forKey: .m)
        }
    }
}
