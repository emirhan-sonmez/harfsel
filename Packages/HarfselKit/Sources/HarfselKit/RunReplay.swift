public enum RunReplayError: Error, Sendable, Equatable {
    case unsupportedVersion(Int)
    case listsHashMismatch(expected: String, actual: String)
}

public enum RunReplayer {
    public static func replay(
        log: RunLog,
        bank: WordBank,
        config: GameConfig = .standard
    ) throws -> RunState {
        guard log.v == RunLog.currentVersion else {
            throw RunReplayError.unsupportedVersion(log.v)
        }
        guard log.lists == bank.listsHash else {
            throw RunReplayError.listsHashMismatch(expected: bank.listsHash, actual: log.lists)
        }
        var state = RunEngine.start(seed: log.seed, bank: bank, config: config)
        for event in log.events {
            state = RunEngine.reduce(state, event, bank: bank, config: config)
        }
        return state
    }
}

public struct RunRecorder: Sendable, Equatable, Codable {
    public let listsHash: String
    public let seed: UInt64
    public let events: [RunEvent]

    public init(seed: UInt64, listsHash: String, startTimeMs: Int = 0) {
        self.seed = seed
        self.listsHash = listsHash
        self.events = [RunEvent.start(t: startTimeMs)]
    }

    public init(seed: UInt64, listsHash: String, events: [RunEvent]) {
        self.seed = seed
        self.listsHash = listsHash
        self.events = events
    }

    public func appending(_ event: RunEvent) -> RunRecorder {
        RunRecorder(seed: seed, listsHash: listsHash, events: events + [event])
    }

    public func buildLog(score: Int) -> RunLog {
        RunLog(
            v: RunLog.currentVersion,
            lists: listsHash,
            seed: seed,
            events: events,
            score: score
        )
    }
}
