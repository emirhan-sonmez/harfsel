import Foundation
import Observation

struct BlockedPlayer: Codable, Sendable, Identifiable, Equatable {
    let playerId: String
    let label: String
    var id: String { playerId }
}

struct ReportTarget: Equatable, Sendable {
    let playerId: String?
    let nickname: String
    let context: String
    let matchId: String?
}

enum ReportReason: String, CaseIterable, Sendable, Identifiable {
    case inappropriate = "Uygunsuz ad"
    case other = "Diğer"
    var id: String { rawValue }
}

@MainActor
@Observable
final class ModerationStore {
    static let blockedDisplayName = "Engellenen oyuncu"

    private(set) var blockedPlayers: [BlockedPlayer] = []
    private(set) var reporting = false
    var selfPlayerId: String?
    private(set) var deviceID: String?
    let demo: Bool
    private let api: LeaderboardAPI
    private var loaded = false

    init(demo: Bool) {
        self.demo = demo
        api = LeaderboardAPI(baseURL: Bundle.main.object(forInfoDictionaryKey: "HarfselAPIBase") as? String)
        if demo {
            deviceID = "00000000-0000-4000-8000-000000000017"
            selfPlayerId = "demo-self"
            loaded = true
        } else {
            reloadIfNeeded()
        }
    }

    func reloadIfNeeded() {
        guard !demo else { return }
        if deviceID == nil {
            deviceID = try? DeviceIdentity.load()
        }
        if !loaded {
            switch LocalFiles.load([BlockedPlayer].self, from: "blocked-players.json") {
            case .loaded(let stored): blockedPlayers = stored; loaded = true
            case .missing: blockedPlayers = []; loaded = true
            case .unreadable: break
            }
        }
    }

    func isBlocked(playerId: String?) -> Bool {
        guard let playerId else { return false }
        return blockedPlayers.contains { $0.playerId == playerId }
    }

    func isSelf(playerId: String?) -> Bool {
        guard let playerId, let selfPlayerId else { return false }
        return playerId == selfPlayerId
    }

    func displayName(_ nickname: String, playerId: String?) -> String {
        isBlocked(playerId: playerId) ? Self.blockedDisplayName : nickname
    }

    func block(playerId: String) {
        guard !demo else { return }
        reloadIfNeeded()
        guard loaded, !blockedPlayers.contains(where: { $0.playerId == playerId }) else { return }
        let suffix = String(playerId.prefix(6)).uppercased()
        blockedPlayers.append(BlockedPlayer(playerId: playerId, label: "Oyuncu #\(suffix)"))
        try? LocalFiles.write(blockedPlayers, to: "blocked-players.json")
    }

    func unblock(playerId: String) {
        guard !demo else { blockedPlayers.removeAll { $0.playerId == playerId }; return }
        reloadIfNeeded()
        guard loaded else { return }
        blockedPlayers.removeAll { $0.playerId == playerId }
        try? LocalFiles.write(blockedPlayers, to: "blocked-players.json")
    }

    func toggleBlock(playerId: String?) {
        guard let playerId else { return }
        if isBlocked(playerId: playerId) {
            unblock(playerId: playerId)
        } else {
            block(playerId: playerId)
        }
    }

    func report(_ target: ReportTarget, reason: ReportReason) async -> String {
        guard !demo else { return "Demo modunda bildirim gönderilmez." }
        reloadIfNeeded()
        guard let deviceID else { return "Cihaz kimliğine erişilemiyor." }
        reporting = true
        defer { reporting = false }
        do {
            try await api.report(
                deviceID: deviceID,
                playerID: target.playerId,
                nickname: target.nickname,
                context: target.context,
                matchID: target.matchId,
                reason: reason.rawValue
            )
            return "Bildirimin alındı."
        } catch APIError.response(429) {
            return "Çok fazla bildirim gönderildi. Biraz sonra yeniden dene."
        } catch {
            return "Bildirim gönderilemedi. Bağlantını kontrol edip yeniden dene."
        }
    }

    func reset(deviceID: String?) {
        blockedPlayers = []
        selfPlayerId = nil
        self.deviceID = deviceID
        loaded = true
    }
}
