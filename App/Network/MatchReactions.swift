import Foundation

struct MatchReaction: Decodable, Sendable, Identifiable {
    let slot: Int
    let reaction: String
    let at: Int64
    var id: String { "\(slot):\(at):\(reaction)" }
}

struct ReactionBubble: Sendable, Identifiable {
    let value: MatchReaction
    let expires: Date
    var id: String { value.id }
}

extension MatchmakingStore {
    var reactionReady: Bool { !reactionSending && ContinuousClock.now >= reactionReadyAt }

    func sendReaction(_ reaction: String, owned: [String]) async -> Bool {
        guard reactionReady, owned.contains(reaction), let match else { return false }
        reactionSending = true
        reactionReadyAt = .now.advanced(by: .seconds(3))
        reactionMessage = nil
        let token = generation
        defer { reactionSending = false }
        if demo { return true }
        guard let deviceID else { reactionMessage = "Cihaz kimliğine erişilemiyor."; return false }
        do {
            try await api.react(matchID: match.matchId, deviceID: deviceID, reaction: reaction)
            return generation == token
        } catch {
            guard generation == token else { return false }
            if case MultiplayerError.response(429, _) = error {
                reactionReadyAt = .now.advanced(by: .seconds(3))
                reactionMessage = "Yeni tepki için 3 saniye bekle."
            } else { reactionMessage = "Tepki gönderilemedi. Bağlantını kontrol et." }
            return false
        }
    }

    func receiveReactions(_ incoming: [MatchReaction], serverNow: Int64) {
        let allowed = Set(MarketCatalog.reactions.values.flatMap { $0 })
        reactions.removeAll { $0.expires <= .now }
        for value in incoming where !seenReactions.contains(value.id) {
            let age = serverNow - value.at
            guard age >= 0, age <= 6000, allowed.contains(value.reaction),
                  let sender = match?.players.first(where: { $0.slot == value.slot }),
                  isPlayerBlocked?(sender.playerId) != true else { continue }
            reactions.removeAll { $0.value.slot == value.slot }
            reactions.append(ReactionBubble(value: value, expires: .now.addingTimeInterval(2)))
        }
        seenReactions = Set(incoming.map(\.id))
    }
}
