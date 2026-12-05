import Foundation
import HarfselKit

struct PlayerProfile: Codable, Sendable {
    var playerId: String? = nil
    var nickname: String? = nil
    var equipped: [String: String]? = nil
    var cosmetics: PublicCosmetics? = nil
    let trophies: Int
    let coins: Int
    let league: String
    let matches: Int
    let wins: Int
    let bestSolo: Int
}

struct JoinResponse: Decodable, Sendable {
    var playerId: String? = nil
    let ticket: String
    let serverNow: Int64
}

struct LobbySeat: Decodable, Sendable {
    var playerId: String? = nil
    var cosmetics: PublicCosmetics? = nil
    let nickname: String
    let trophies: Int
    let bot: Bool
}

struct MatchPlayer: Decodable, Sendable, Identifiable {
    var playerId: String? = nil
    var cosmetics: PublicCosmetics? = nil
    let slot: Int
    let nickname: String
    let trophies: Int
    let league: String
    let bot: Bool
    var id: Int { slot }
}

struct MatchInfo: Decodable, Sendable {
    let matchId: String
    let seed: UInt64
    let startAt: Int64
    let you: Int
    let players: [MatchPlayer]

    enum CodingKeys: String, CodingKey { case matchId, seed, startAt, you, players }

    init(matchId: String, seed: UInt64, startAt: Int64, you: Int, players: [MatchPlayer]) {
        self.matchId = matchId
        self.seed = seed
        self.startAt = startAt
        self.you = you
        self.players = players
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        matchId = try values.decode(String.self, forKey: .matchId)
        if let text = try? values.decode(String.self, forKey: .seed) {
            guard let number = UInt64(text) else {
                throw DecodingError.dataCorruptedError(forKey: .seed, in: values, debugDescription: "Invalid seed")
            }
            seed = number
        } else { seed = try values.decode(UInt64.self, forKey: .seed) }
        startAt = try values.decode(Int64.self, forKey: .startAt)
        you = try values.decode(Int.self, forKey: .you)
        players = try values.decode([MatchPlayer].self, forKey: .players)
    }
}

struct LobbyResponse: Decodable, Sendable {
    enum State: String, Decodable, Sendable { case waiting, matched, expired }
    var you: Int? = nil
    let state: State
    let seats: [LobbySeat]
    let fillAt: Int64
    let serverNow: Int64
    let match: MatchInfo?
}

struct LiveBoard: Codable, Sendable, Equatable {
    let len: Int
    let rows: [String]
    let typing: Int
    let lock: Bool
}

struct MatchProgress: Encodable, Sendable {
    let matchId: String
    let deviceId: String
    let stage: Int
    let phase: String
    let kasa: Int
    let wordsSolved: Int
    let board: LiveBoard?

    enum CodingKeys: String, CodingKey { case matchId, deviceId, stage, phase, kasa, wordsSolved, board }

    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(matchId, forKey: .matchId)
        try values.encode(deviceId, forKey: .deviceId)
        try values.encode(stage, forKey: .stage)
        try values.encode(phase, forKey: .phase)
        try values.encode(kasa, forKey: .kasa)
        try values.encode(wordsSolved, forKey: .wordsSolved)
        try values.encode(board, forKey: .board)
    }
}

struct PlayerProgress: Decodable, Sendable, Identifiable {
    var playerId: String? = nil
    var cosmetics: PublicCosmetics? = nil
    let slot: Int
    let nickname: String
    let stage: Int
    let phase: String
    let kasa: Int
    let wordsSolved: Int
    let finished: Bool
    let score: Int?
    var board: LiveBoard? = nil
    var id: Int { slot }
}

struct ProgressResponse: Decodable, Sendable {
    var reactions: [MatchReaction]? = nil
    let serverNow: Int64
    let players: [PlayerProgress]
}

struct MatchStanding: Decodable, Sendable, Identifiable {
    var playerId: String? = nil
    var cosmetics: PublicCosmetics? = nil
    let slot: Int
    let nickname: String
    let score: Int
    let rank: Int
    let bot: Bool
    var id: Int { slot }
}

struct MatchReward: Decodable, Sendable {
    let rank: Int
    let trophiesDelta: Int
    let coinsDelta: Int
    let trophies: Int
    let coins: Int
    let league: String
}

struct MatchResult: Decodable, Sendable {
    enum State: String, Decodable, Sendable { case pending, final }
    let state: State
    let serverNow: Int64
    let standings: [MatchStanding]
    let you: MatchReward?
    var players: [PlayerProgress]? = nil
}

struct MatchFinishResponse: Decodable, Sendable {
    let accepted: Bool
    let score: Int?
    let reason: String?
}

struct PendingMatchFinish: Codable, Sendable, Identifiable {
    let matchId: String
    let deviceId: String
    let log: RunLog
    var id: String { matchId }
}
