import Foundation
import Observation
import Network
import HarfselKit

struct RunSubmissionStatus: Sendable, Equatable {
    let message: String
    let needsNicknameChange: Bool
}

@MainActor
@Observable
final class LeaderboardStore {
    private(set) var board: LeaderboardResponse?
    private(set) var loading = false
    private(set) var offline = false
    private(set) var boardMessage: String?
    private(set) var submissionMessage: String?
    private(set) var submissionStatuses: [UUID: RunSubmissionStatus] = [:]
    private(set) var pending: [PendingRun] = []
    private(set) var submittedIDs: [UUID] = []
    private(set) var blockedNames: [String] = []
    private(set) var sending = false
    private(set) var deviceID: String?
    private(set) var coinsEarned: [UUID: Int] = [:]
    let demo: Bool
    private let api: LeaderboardAPI
    private var requestID = UUID()
    private var pendingLoaded = false
    private var submittedLoaded = false
    private var blockedLoaded = false
    private var needsRetry = false
    @ObservationIgnored var onSelfPlayerId: (@MainActor (String) -> Void)?
    @ObservationIgnored private let monitor = NWPathMonitor()

    init(demo: Bool) {
        self.demo = demo
        api = LeaderboardAPI(baseURL: Bundle.main.object(forInfoDictionaryKey: "HarfselAPIBase") as? String)
        if demo {
            deviceID = "00000000-0000-4000-8000-000000000017"
            pendingLoaded = true
            submittedLoaded = true
            blockedLoaded = true
        } else {
            reloadIfNeeded()
            monitor.pathUpdateHandler = { [weak self] path in
                guard path.status == .satisfied else { return }
                Task { @MainActor [weak self] in await self?.retryPending() }
            }
            monitor.start(queue: DispatchQueue(label: "com.emirhansonmez.harfsel.reachability"))
        }
    }

    func submissionStatus(for id: UUID) -> RunSubmissionStatus? {
        submissionStatuses[id]
    }

    func reloadIfNeeded() {
        guard !demo else { return }
        if deviceID == nil {
            deviceID = try? DeviceIdentity.load()
        }
        if !pendingLoaded {
            switch LocalFiles.load([PendingRun].self, from: "pending-runs.json") {
            case .loaded(let stored): pending = stored; pendingLoaded = true
            case .missing: pending = []; pendingLoaded = true
            case .unreadable: break
            }
        }
        if !submittedLoaded {
            switch LocalFiles.load([UUID].self, from: "submitted-runs.json") {
            case .loaded(let stored): submittedIDs = stored; submittedLoaded = true
            case .missing: submittedIDs = []; submittedLoaded = true
            case .unreadable: break
            }
        }
        if !blockedLoaded {
            switch LocalFiles.load([String].self, from: "blocked-names.json") {
            case .loaded(let stored): blockedNames = stored; blockedLoaded = true
            case .missing: blockedNames = []; blockedLoaded = true
            case .unreadable: break
            }
        }
    }

    func load(_ period: LeaderboardPeriod) async {
        if demo {
            board = period == .trophies ? Self.demoTrophies : Self.demoBoard
            return
        }
        reloadIfNeeded()
        let queryDeviceID = submittedIDs.isEmpty ? nil : deviceID
        let token = UUID()
        requestID = token
        loading = true
        offline = false
        boardMessage = nil
        let filename = "leaderboard-\(period.rawValue)-\(queryDeviceID ?? "public").json"
        board = try? LocalFiles.read(LeaderboardResponse.self, from: filename)
        do {
            let response = try await api.leaderboard(period: period, deviceID: queryDeviceID)
            guard requestID == token else { return }
            board = response
            if let pid = response.selfPlayerId { onSelfPlayerId?(pid) }
            try? LocalFiles.write(response, to: filename)
        } catch {
            guard requestID == token else { return }
            offline = true
            boardMessage = board == nil ? "Bağlantı kurulamadı. Yeniden deneyebilirsin." : "Çevrimdışısın. Son kaydedilen liste gösteriliyor."
        }
        if requestID == token { loading = false }
    }

    func submit(id: UUID, nickname: String, log: RunLog) async {
        guard !demo else { setStatus(for: id, message: "Demo puanları gönderilmez."); return }
        reloadIfNeeded()
        guard let deviceID else { setStatus(for: id, message: "Cihaz kimliğine erişilemiyor."); return }
        guard pendingLoaded, submittedLoaded else {
            setStatus(for: id, message: "Kayıtlı verilere erişilemiyor. Lütfen yeniden dene.")
            return
        }
        let cleanNickname = NicknamePolicy.clean(nickname)
        if let error = NicknamePolicy().error(for: cleanNickname) { setStatus(for: id, message: error); return }
        guard !submittedIDs.contains(id) else { setStatus(for: id, message: "Bu puan zaten gönderildi."); return }
        if let existingIndex = pending.firstIndex(where: { $0.id == id }) {
            if pending[existingIndex].nickname != cleanNickname {
                var updated = pending
                updated[existingIndex] = PendingRun(id: id, deviceId: deviceID, nickname: cleanNickname, log: log)
                do {
                    try LocalFiles.write(updated, to: "pending-runs.json")
                    pending = updated
                } catch {
                    setStatus(for: id, message: "Puan kaydedilemedi. Lütfen yeniden dene.")
                    return
                }
            }
        } else {
            guard pending.count < 100 else {
                setStatus(for: id, message: "Bekleyen puanlar gönderilince yeniden deneyebilirsin.")
                return
            }
            let entry = PendingRun(id: id, deviceId: deviceID, nickname: cleanNickname, log: log)
            do {
                try LocalFiles.write(pending + [entry], to: "pending-runs.json")
                pending.append(entry)
            } catch {
                setStatus(for: id, message: "Puan kaydedilemedi. Lütfen yeniden dene.")
                return
            }
        }
        setStatus(for: id, message: "Puanın kaydedildi; bağlantı kurulunca gönderilecek.")
        await retryPending()
    }

    func retryPending() async {
        guard !demo else { return }
        reloadIfNeeded()
        guard pendingLoaded, submittedLoaded, !pending.isEmpty else { return }
        if sending {
            needsRetry = true
            return
        }
        sending = true
        defer { sending = false }
        var attempted: Set<UUID> = []
        while !Task.isCancelled {
            guard let entry = pending.first(where: { !attempted.contains($0.id) }) else {
                if needsRetry {
                    needsRetry = false
                    attempted.removeAll()
                    continue
                }
                break
            }
            needsRetry = false
            attempted.insert(entry.id)
            if submittedIDs.contains(entry.id) {
                do { try removePending(entry.id) } catch { return }
                continue
            }
            do {
                let result = try await api.submit(entry)
                if result.accepted {
                    if let coins = result.coinsDelta { coinsEarned[entry.id] = coins }
                    if !submittedIDs.contains(entry.id) { submittedIDs.append(entry.id) }
                    let message = result.rank.map { "Puanın onaylandı. Sıralaman: \($0)." } ?? "Puanın onaylandı."
                    setStatus(for: entry.id, message: message)
                    do {
                        try LocalFiles.write(submittedIDs, to: "submitted-runs.json")
                        try removePending(entry.id)
                    } catch { return }
                } else {
                    switch result.reason {
                    case "nickname":
                        setStatus(for: entry.id,
                                  message: "Bu takma ad kabul edilmedi. Başka bir takma ad seçip yeniden gönderebilirsin.",
                                  needsNicknameChange: true)
                        do { try removePending(entry.id) } catch { return }
                    case "lists":
                        setStatus(for: entry.id,
                                  message: "Kelime listesi güncellendi. Uygulamayı güncelleyince puanların yeniden gönderilebilir.")
                    case "rate":
                        setStatus(for: entry.id,
                                  message: "Çok fazla gönderim yapıldı. Puanın cihazda saklanıyor, biraz sonra yeniden gönderilecek.")
                        return
                    default:
                        setStatus(for: entry.id, message: "Bu oyun doğrulanamadı.")
                        do { try removePending(entry.id) } catch { return }
                    }
                }
            } catch APIError.response(429) {
                setStatus(for: entry.id,
                          message: "Çok fazla gönderim yapıldı. Puanın cihazda saklanıyor, biraz sonra yeniden gönderilecek.")
                return
            } catch APIError.response(let code) where (400...499).contains(code) && code != 408 && code != 429 {
                setStatus(for: entry.id, message: "Bu oyun doğrulanamadı.")
                do { try removePending(entry.id) } catch { return }
            } catch {
                setStatus(for: entry.id, message: "Puanın cihazda saklanıyor. Bağlantı gelince yeniden gönderilecek.")
                return
            }
        }
    }

    func deleteServerData() async throws {
        reloadIfNeeded()
        guard let deviceID else { throw APIError.configuration }
        try await api.deleteAccount(deviceID: deviceID)
    }

    func reset(deviceID: String?) {
        requestID = UUID()
        board = nil
        loading = false
        offline = false
        boardMessage = nil
        submissionMessage = nil
        submissionStatuses = [:]
        pending = []
        submittedIDs = []
        blockedNames = []
        coinsEarned = [:]
        sending = false
        needsRetry = false
        self.deviceID = deviceID
        pendingLoaded = true
        submittedLoaded = true
        blockedLoaded = true
    }

    func unblockAll() {
        guard !demo else { blockedNames = []; return }
        reloadIfNeeded()
        guard blockedLoaded else { return }
        blockedNames = []
        try? LocalFiles.write(blockedNames, to: "blocked-names.json")
    }

    private func setStatus(for id: UUID, message: String, needsNicknameChange: Bool = false) {
        submissionStatuses[id] = RunSubmissionStatus(message: message, needsNicknameChange: needsNicknameChange)
        submissionMessage = message
    }

    private func removePending(_ id: UUID) throws {
        let updated = pending.filter { $0.id != id }
        try LocalFiles.write(updated, to: "pending-runs.json")
        pending = updated
    }

    private static let demoBoard = LeaderboardResponse(selfPlayerId: "demo-self", entries: [
        LeaderboardEntry(playerId: "demo-1", rank: 1, nickname: "KelimeGezgini", score: 14820),
        LeaderboardEntry(playerId: "demo-2", rank: 2, nickname: "MaviDefter", score: 13640),
        LeaderboardEntry(playerId: "demo-self", rank: 3, nickname: "İnceFikir", score: 12480),
        LeaderboardEntry(playerId: "demo-4", rank: 4, nickname: "BirHarfDaha", score: 11260),
        LeaderboardEntry(playerId: "demo-5", rank: 5, nickname: "SözcükBahçesi", score: 10840),
        LeaderboardEntry(playerId: "demo-6", rank: 6, nickname: "AkşamÇayı", score: 9720)
    ], me: LeaderboardPosition(rank: 3, score: 12480))

    private static let demoTrophies = LeaderboardResponse(selfPlayerId: "demo-self", entries: [
        LeaderboardEntry(playerId: "demo-1", rank: 1, nickname: "KelimeGezgini", score: 1840),
        LeaderboardEntry(playerId: "demo-2", rank: 2, nickname: "MaviDefter", score: 840),
        LeaderboardEntry(playerId: "demo-self", rank: 3, nickname: "İnceFikir", score: 760)
    ], me: LeaderboardPosition(rank: 3, score: 760))
}
