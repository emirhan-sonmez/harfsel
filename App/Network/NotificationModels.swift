import Foundation

struct NotificationStanding: Codable, Sendable, Equatable {
    var slot: Int? = nil
    let nickname: String
    let score: Int
    let rank: Int
    let bot: Bool
    var cosmetics: PublicCosmetics? = nil

    var effectiveSlot: Int { slot ?? rank }
}

struct MatchResultNotification: Codable, Sendable, Equatable {
    let matchId: String
    let rank: Int
    let score: Int
    let standings: [NotificationStanding]
    let trophiesDelta: Int
    let coinsDelta: Int
    let trophies: Int
    let league: String
    var you: Int? = nil
    var coins: Int? = nil

    var youSlot: Int {
        you ?? standings.first(where: { $0.rank == rank && !$0.bot })?.effectiveSlot ?? rank
    }

    var matchStandings: [MatchStanding] {
        standings.map {
            MatchStanding(cosmetics: $0.cosmetics, slot: $0.effectiveSlot, nickname: $0.nickname,
                          score: $0.score, rank: $0.rank, bot: $0.bot)
        }
    }

    var opponentNames: [String] {
        let target = youSlot
        return standings.filter { $0.effectiveSlot != target }.map(\.nickname)
    }

    var summaryLine: String {
        "Yarış sonucu · \(rank). oldun · \(score.trFormatted) puan · \(Self.signed(trophiesDelta)) kupa · \(Self.signed(coinsDelta)) sikke"
    }

    static func signed(_ value: Int) -> String {
        value >= 0 ? "+\(value)" : "−\(-value)"
    }
}

struct InboxNotification: Codable, Sendable, Identifiable, Equatable {
    let id: String
    let kind: String
    let createdAt: Int64
    var readAt: Int64?
    let payload: MatchResultNotification

    var isUnread: Bool { readAt == nil }
    var createdDate: Date { Date(timeIntervalSince1970: Double(createdAt) / 1000) }
}

struct NotificationsResponse: Decodable, Sendable {
    let unread: Int
    let items: [InboxNotification]
}
