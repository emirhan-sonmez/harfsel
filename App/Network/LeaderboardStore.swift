import Foundation
import Observation
import Network
import HarfselKit

@MainActor
@Observable
final class LeaderboardStore {
    private(set) var board: LeaderboardResponse?
    private(set) var loading = false
    private(set) var offline = false
    private(set) var boardMessage: String?
    private(set) var submissionMessage: String?
    private(set) var submissionRunID: UUID?
    private(set) var pending: [PendingRun]
    private(set) var submittedIDs: [UUID]
    private(set) var blockedNames: [String]
    private(set) var sending = false
    let deviceID: String?
    let demo: Bool
    private let api: LeaderboardAPI
    private var requestID = UUID()
    @ObservationIgnored private let monitor = NWPathMonitor()

    init(demo: Bool) {
        self.demo = demo
        deviceID = demo ? "00000000-0000-4000-8000-000000000017" : try? DeviceIdentity.load()
        api = LeaderboardAPI(baseURL: Bundle.main.object(forInfoDictionaryKey: "HarfselAPIBase") as? String)
        pending = demo ? [] : (try? LocalFiles.read([PendingRun].self, from: "pending-runs.json")) ?? []
        submittedIDs = demo ? [] : (try? LocalFiles.read([UUID].self, from: "submitted-runs.json")) ?? []
        blockedNames = demo ? [] : (try? LocalFiles.read([String].self, from: "blocked-names.json")) ?? []
        if !demo {
            monitor.pathUpdateHandler = { [weak self] path in
                guard path.status == .satisfied else { return }
                Task { @MainActor [weak self] in await self?.retryPending() }
            }
            monitor.start(queue: DispatchQueue(label: "com.emirhansonmez.harfsel.reachability"))
        }
    }

    func load(_ period: LeaderboardPeriod) async {
        if demo {
            board = Self.demoBoard
            return
        }
        guard let deviceID else {
            boardMessage = "Cihaz kimliğine erişilemiyor. Cihazın kilidini açıp uygulamayı yeniden aç."
            return
        }
        let token = UUID()
        requestID = token
        loading = true
        offline = false
        boardMessage = nil
        let filename = "leaderboard-\(period.rawValue)-\(deviceID).json"
        board = try? LocalFiles.read(LeaderboardResponse.self, from: filename)
        do {
            let response = try await api.leaderboard(period: period, deviceID: deviceID)
            guard requestID == token else { return }
            board = response
            try? LocalFiles.write(response, to: filename)
        } catch {
            guard requestID == token else { return }
            offline = true
            boardMessage = board == nil ? "Bağlantı kurulamadı. Yeniden deneyebilirsin." : "Çevrimdışısın. Son kaydedilen liste gösteriliyor."
        }
        if requestID == token { loading = false }
    }

    func submit(id: UUID, nickname: String, log: RunLog) async {
        submissionRunID = id
        guard !demo else { submissionMessage = "Demo puanları gönderilmez."; return }
        guard let deviceID else { submissionMessage = "Cihaz kimliğine erişilemiyor."; return }
        if let error = NicknamePolicy().error(for: nickname) { submissionMessage = error; return }
        guard !submittedIDs.contains(id) else { submissionMessage = "Bu puan zaten gönderildi."; return }
        if !pending.contains(where: { $0.id == id }) {
            guard pending.count < 100 else {
                submissionMessage = "Bekleyen puanlar gönderilince yeniden deneyebilirsin."
                return
            }
            let entry = PendingRun(id: id, deviceId: deviceID, nickname: nickname, log: log)
            do {
                try LocalFiles.write(pending + [entry], to: "pending-runs.json")
                pending.append(entry)
            } catch {
                submissionMessage = "Puan kaydedilemedi. Lütfen yeniden dene."
                return
            }
        }
        submissionMessage = "Puanın kaydedildi; bağlantı kurulunca gönderilecek."
        await retryPending()
    }

    func retryPending() async {
        guard !demo, !sending, !pending.isEmpty else { return }
        sending = true
        defer { sending = false }
        for entry in pending {
            guard !Task.isCancelled else { return }
            submissionRunID = entry.id
            if submittedIDs.contains(entry.id) {
                do { try removePending(entry.id) } catch { return }
                continue
            }
            do {
                let result = try await api.submit(entry)
                if result.accepted {
                    if !submittedIDs.contains(entry.id) { submittedIDs.append(entry.id) }
                    submissionMessage = result.rank.map { "Puanın onaylandı. Sıralaman: \($0)." } ?? "Puanın onaylandı."
                    try LocalFiles.write(submittedIDs, to: "submitted-runs.json")
                } else {
                    submissionMessage = "Bu oyun doğrulanamadı. Yeni bir oyunla tekrar deneyebilirsin."
                }
                try removePending(entry.id)
            } catch APIError.response(let code) where (400...499).contains(code) && code != 408 && code != 429 {
                submissionMessage = "Gönderim kabul edilmedi. Takma adını kontrol edip yeniden dene."
                do { try removePending(entry.id) } catch { return }
            } catch {
                submissionMessage = "Puanın cihazda saklanıyor. Bağlantı gelince yeniden gönderilecek."
                return
            }
        }
    }

    func report(_ nickname: String) async -> String {
        guard !demo else { return "Demo listesinde bildirim gönderilmez." }
        guard let deviceID else { return "Cihaz kimliğine erişilemiyor." }
        do {
            try await api.report(nickname: nickname, deviceID: deviceID)
            block(nickname)
            return "Bildirimin alındı. Bu takma ad cihazında gizlendi."
        } catch {
            return "Bildirim gönderilemedi. Bağlantını kontrol edip yeniden dene."
        }
    }

    func block(_ nickname: String) {
        guard !demo, !blockedNames.contains(nickname) else { return }
        blockedNames.append(nickname)
        try? LocalFiles.write(blockedNames, to: "blocked-names.json")
    }

    func unblockAll() {
        blockedNames = []
        if !demo { try? LocalFiles.write(blockedNames, to: "blocked-names.json") }
    }

    private func removePending(_ id: UUID) throws {
        let updated = pending.filter { $0.id != id }
        try LocalFiles.write(updated, to: "pending-runs.json")
        pending = updated
    }

    private static let demoBoard = LeaderboardResponse(entries: [
        LeaderboardEntry(rank: 1, nickname: "KelimeGezgini", score: 14820),
        LeaderboardEntry(rank: 2, nickname: "MaviDefter", score: 13640),
        LeaderboardEntry(rank: 3, nickname: "İnceFikir", score: 12480),
        LeaderboardEntry(rank: 4, nickname: "BirHarfDaha", score: 11260),
        LeaderboardEntry(rank: 5, nickname: "SözcükBahçesi", score: 10840),
        LeaderboardEntry(rank: 6, nickname: "AkşamÇayı", score: 9720)
    ], me: LeaderboardPosition(rank: 3, score: 12480))
}
