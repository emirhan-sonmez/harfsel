public enum RunReplayError: Error, Sendable, Equatable {
    case unsupportedVersion(Int)
    case listsHashMismatch(expected: String, actual: String)
}

public enum RunReplayer {
    public static func replay(
        log: RunLog,
        bank: WordBank,
        config: GameConfig? = nil
    ) throws -> RunState {
        guard (1...RunLog.currentVersion).contains(log.v) else {
            throw RunReplayError.unsupportedVersion(log.v)
        }
        guard log.lists == bank.listsHash else {
            throw RunReplayError.listsHashMismatch(expected: bank.listsHash, actual: log.lists)
        }
        let config = config ?? GameConfig.forVersion(log.v)
        var state = RunEngine.start(seed: log.seed, bank: bank, config: config, mode: log.mode)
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
    public let mode: GameMode

    public init(seed: UInt64, listsHash: String, startTimeMs: Int = 0, mode: GameMode = .solo) {
        self.seed = seed
        self.listsHash = listsHash
        self.events = [RunEvent.start(t: startTimeMs)]
        self.mode = mode
    }

    public init(seed: UInt64, listsHash: String, events: [RunEvent], mode: GameMode = .solo) {
        self.seed = seed
        self.listsHash = listsHash
        self.events = events
        self.mode = mode
    }

    public func appending(_ event: RunEvent) -> RunRecorder {
        RunRecorder(seed: seed, listsHash: listsHash, events: events + [event], mode: mode)
    }

    public func buildLog(score: Int) -> RunLog {
        RunLog(
            v: RunLog.currentVersion,
            lists: listsHash,
            seed: seed,
            events: events,
            score: score,
            mode: mode
        )
    }
}
