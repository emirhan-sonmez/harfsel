import Foundation
import Observation

@MainActor
@Observable
final class MatchmakingStore {
    let demo: Bool
    let api: MultiplayerAPI
    var profile: PlayerProfile?
    var profileOffline = false
    var reactions: [ReactionBubble] = []
    var reactionMessage: String?
    var reactionSending = false
    var reactionReadyAt: ContinuousClock.Instant = .now
    var seenReactions: Set<String> = []
    @ObservationIgnored var onProfile: (@MainActor (PlayerProfile) async -> Void)?
    @ObservationIgnored var onSelfPlayerId: (@MainActor (String) -> Void)?
    @ObservationIgnored var isPlayerBlocked: (@MainActor (String?) -> Bool)?
    var presented = false
    var joining = false
    var leaving = false
    var ticket: String?
    var lobby: LobbyResponse?
    var match: MatchInfo?
    var players: [PlayerProgress] = []
    var result: MatchResult?
    var message: String?
    var finishMessage: String?
    var needsNickname = false
    var submitting = false
    var resultPolling = false
    var serverOffsetMs: Double = 0
    var deviceID: String?
    var pending: [PendingMatchFinish] = []
    var pendingLoaded = false
    var pendingSaved = true
    var profileLoaded = false
    var generation = UUID()
    @ObservationIgnored var clockSamples: [Double] = []
    @ObservationIgnored var lobbyTask: Task<Void, Never>?
    @ObservationIgnored var progressTask: Task<Void, Never>?
    @ObservationIgnored var resultTask: Task<Void, Never>?
    @ObservationIgnored var finishTask: Task<Void, Never>?
    @ObservationIgnored var onMatch: (@MainActor (MatchInfo, ContinuousClock.Instant) -> Void)?
    @ObservationIgnored var onFinishSubmitted: (@MainActor (String) async -> Void)?
    @ObservationIgnored var onFinalResult: (@MainActor (String) -> Void)?

    init(demo: Bool, api: MultiplayerAPI? = nil) {
        self.demo = demo
        self.api = api ?? MultiplayerAPI(baseURL: Bundle.main.object(forInfoDictionaryKey: "HarfselAPIBase") as? String)
        if demo { profile = MultiplayerDemo.profile }
        else { reloadIfNeeded() }
    }

    var serverNowMs: Double { Date().timeIntervalSince1970 * 1000 + serverOffsetMs }

    func synchronize<Value>(_ response: TimedResponse<Value>, serverNow: Int64) {
        clockSamples.append(Double(serverNow) - response.sentAtMs - response.roundTripMs / 2)
        clockSamples = Array(clockSamples.suffix(5))
        let sorted = clockSamples.sorted()
        let middle = sorted.count / 2
        serverOffsetMs = sorted.count.isMultiple(of: 2)
            ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }

    func reloadIfNeeded() {
        guard !demo else { return }
        if deviceID == nil { deviceID = try? DeviceIdentity.load() }
        if !profileLoaded {
            switch LocalFiles.load(PlayerProfile.self, from: "profile.json") {
            case .loaded(let saved): profile = saved; profileLoaded = true
            case .missing: profileLoaded = true
            case .unreadable: break
            }
        }
        if !pendingLoaded {
            switch LocalFiles.load([PendingMatchFinish].self, from: "pending-matches.json") {
            case .loaded(let saved): pending = saved; pendingLoaded = true
            case .missing: pendingLoaded = true
            case .unreadable: break
            }
        }
    }

    func refreshProfile() async {
        guard !demo else { return }
        reloadIfNeeded()
        guard let deviceID else { profileOffline = true; return }
        do {
            profile = try await api.profile(deviceID: deviceID)
            profileLoaded = true
            profileOffline = false
            if let profile {
                if let pid = profile.playerId { onSelfPlayerId?(pid) }
                try? LocalFiles.write(profile, to: "profile.json")
                await onProfile?(profile)
            }
        } catch { profileOffline = true }
    }

    func join(nickname: String) async {
        guard !joining, !leaving, ticket == nil else { return }
        if demo { configureDemo(screen: "lobby"); return }
        reloadIfNeeded()
        presented = true
        message = nil
        needsNickname = false
        let clean = NicknamePolicy.clean(nickname)
        if let error = NicknamePolicy().error(for: clean) {
            message = error
            needsNickname = true
            return
        }
        guard let deviceID, pendingLoaded else {
            message = "Cihaz kayıtlarına erişilemiyor. Yeniden dene."
            return
        }
        guard pending.count < 100 else {
            message = "Bekleyen yarış kayıtları gönderilince yeniden deneyebilirsin."
            return
        }
        stopSession()
        presented = true
        match = nil
        lobby = nil
        players = []
        result = nil
        finishMessage = nil
        joining = true
        defer { joining = false }
        do {
            let response = try await api.join(deviceID: deviceID, nickname: clean)
            synchronize(response, serverNow: response.value.serverNow)
            if let pid = response.value.playerId { onSelfPlayerId?(pid) }
            ticket = response.value.ticket
            pollLobby()
        } catch {
            if case MultiplayerError.response(_, "nickname") = error { needsNickname = true }
            message = errorMessage(error)
        }
    }

    func leave() async -> Bool {
        guard !joining, !leaving else { return false }
        if demo { dismiss(); return true }
        guard let ticket else { dismiss(); return true }
        leaving = true
        lobbyTask?.cancel()
        defer { leaving = false }
        do {
            try await api.leave(ticket: ticket)
            self.ticket = nil
            dismiss()
            return true
        } catch {
            message = "Ayrılma onaylanamadı. Lobi yeniden kontrol ediliyor."
            pollLobby()
            return false
        }
    }

    func dismiss() {
        stopSession()
        presented = false
    }

    func stopSession() {
        generation = UUID()
        reactions = []
        seenReactions = []
        reactionMessage = nil
        lobbyTask?.cancel()
        progressTask?.cancel()
        resultTask?.cancel()
        lobbyTask = nil
        progressTask = nil
        resultTask = nil
        resultPolling = false
    }

    func reset(deviceID: String?) {
        stopSession()
        finishTask?.cancel()
        finishTask = nil
        profile = nil
        profileOffline = false
        presented = false
        joining = false
        leaving = false
        ticket = nil
        lobby = nil
        match = nil
        players = []
        result = nil
        message = nil
        finishMessage = nil
        needsNickname = false
        submitting = false
        pending = []
        pendingLoaded = true
        pendingSaved = true
        profileLoaded = true
        self.deviceID = deviceID
        clockSamples = []
        serverOffsetMs = 0
    }

    func activate() {
        reloadIfNeeded()
        retryFinishes()
        if ticket != nil, match == nil, !joining, !leaving { pollLobby() }
    }

    func errorMessage(_ error: any Error) -> String {
        (error as? MultiplayerError)?.message ?? "Bağlantı kurulamadı. Yeniden dene."
    }
}
