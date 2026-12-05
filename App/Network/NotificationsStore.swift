import Foundation
import Observation

@MainActor
@Observable
final class NotificationsStore {
    let demo: Bool
    let api: MultiplayerAPI
    var items: [InboxNotification] = []
    var unread = 0
    var loading = false
    var message: String?
    var banner: InboxNotification?
    private var awaitingMatches: [String: Int64] = [:]
    private var knownIDs: Set<String> = []
    private var hasLoadedOnce = false
    private var isForeground = true
    private var refreshing = false
    private var deviceID: String?
    private var itemsLoaded = false
    private var awaitingLoaded = false
    private var pollGeneration = UUID()
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var bannerTask: Task<Void, Never>?
    @ObservationIgnored var activeMatchID: (@MainActor () -> String?)?
    @ObservationIgnored var onNewResult: (@MainActor () async -> Void)?

    private static let pollIntervalSeconds = 15
    private static let awaitingTTLMs: Int64 = 20 * 60 * 1000

    init(demo: Bool, api: MultiplayerAPI) {
        self.demo = demo
        self.api = api
        if demo {
            let demoItems = MultiplayerDemo.notifications()
            items = demoItems
            unread = demoItems.filter(\.isUnread).count
            knownIDs = Set(demoItems.map(\.id))
            hasLoadedOnce = true
        } else {
            reloadIfNeeded()
        }
    }

    func item(id: String) -> InboxNotification? {
        items.first { $0.id == id }
    }

    func reloadIfNeeded() {
        guard !demo else { return }
        if deviceID == nil { deviceID = try? DeviceIdentity.load() }
        if !itemsLoaded {
            switch LocalFiles.load([InboxNotification].self, from: "notifications.json") {
            case .loaded(let saved):
                items = saved
                unread = saved.filter(\.isUnread).count
                knownIDs.formUnion(saved.map(\.id))
                itemsLoaded = true
            case .missing:
                itemsLoaded = true
            case .unreadable:
                break
            }
        }
        if !awaitingLoaded {
            switch LocalFiles.load([String: Int64].self, from: "awaiting-matches.json") {
            case .loaded(let saved):
                awaitingMatches = saved
                pruneAwaiting()
                awaitingLoaded = true
            case .missing:
                awaitingLoaded = true
            case .unreadable:
                break
            }
        }
    }

    func setForeground(_ active: Bool) {
        isForeground = active
        if active {
            reloadIfNeeded()
            updatePolling()
        } else {
            pollTask?.cancel()
            pollTask = nil
        }
    }

    func trackSubmittedMatch(_ matchID: String) async {
        guard !demo else { return }
        reloadIfNeeded()
        if !items.contains(where: { $0.payload.matchId == matchID }) {
            awaitingMatches[matchID] = nowMs()
            pruneAwaiting()
            saveAwaiting()
        }
        await refresh()
        updatePolling()
    }

    func resolveMatch(_ matchID: String) {
        if awaitingMatches.removeValue(forKey: matchID) != nil {
            saveAwaiting()
        }
        updatePolling()
    }

    func refresh() async {
        guard !demo, !refreshing else { return }
        reloadIfNeeded()
        guard let deviceID else { return }
        refreshing = true
        if items.isEmpty { loading = true }
        defer {
            refreshing = false
            loading = false
        }
        do {
            let response = try await api.notifications(deviceID: deviceID)
            let suppressed = activeMatchID?()
            let freshUnread = isForeground ? response.items.first { item in
                item.isUnread
                    && !knownIDs.contains(item.id)
                    && item.payload.matchId != suppressed
                    && (hasLoadedOnce || awaitingMatches[item.payload.matchId] != nil)
            } : nil
            let hadNewResult = response.items.contains { !knownIDs.contains($0.id) } && hasLoadedOnce
            knownIDs.formUnion(response.items.map(\.id))
            items = response.items
            unread = response.unread
            hasLoadedOnce = true
            message = nil
            saveItems()
            let resolvedIDs = Set(response.items.map(\.payload.matchId))
            let beforeCount = awaitingMatches.count
            awaitingMatches = awaitingMatches.filter { !resolvedIDs.contains($0.key) }
            pruneAwaiting()
            if awaitingMatches.count != beforeCount { saveAwaiting() }
            updatePolling()
            if let freshUnread {
                showBanner(freshUnread)
            }
            if freshUnread != nil || hadNewResult {
                await onNewResult?()
            }
        } catch {
            if items.isEmpty {
                message = "Bildirimler yüklenemedi. Yeniden dene."
            }
        }
    }

    func markRead(id: String) async {
        guard let index = items.firstIndex(where: { $0.id == id }), items[index].isUnread else { return }
        items[index].readAt = nowMs()
        unread = max(0, unread - 1)
        if banner?.id == id { dismissBanner() }
        if demo { return }
        saveItems()
        reloadIfNeeded()
        guard let deviceID else { return }
        try? await api.markNotificationsRead(deviceID: deviceID, ids: [id])
    }

    func markAllRead() async {
        guard unread > 0 || items.contains(where: \.isUnread) else { return }
        let stamp = nowMs()
        for index in items.indices where items[index].readAt == nil {
            items[index].readAt = stamp
        }
        unread = 0
        dismissBanner()
        if demo { return }
        saveItems()
        reloadIfNeeded()
        guard let deviceID else { return }
        try? await api.markNotificationsRead(deviceID: deviceID, all: true)
    }

    func reset(deviceID: String?) {
        pollTask?.cancel()
        pollTask = nil
        bannerTask?.cancel()
        bannerTask = nil
        pollGeneration = UUID()
        items = []
        unread = 0
        banner = nil
        message = nil
        awaitingMatches = [:]
        knownIDs = []
        hasLoadedOnce = false
        self.deviceID = deviceID
    }

    func dismissBanner() {
        bannerTask?.cancel()
        bannerTask = nil
        banner = nil
    }

    private func showBanner(_ item: InboxNotification) {
        bannerTask?.cancel()
        banner = item
        bannerTask = Task { @MainActor [weak self] in
            do { try await ContinuousClock().sleep(for: .seconds(5)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            if self.banner?.id == item.id {
                self.banner = nil
            }
            self.bannerTask = nil
        }
    }

    private func updatePolling() {
        pruneAwaiting()
        guard !demo, isForeground, !awaitingMatches.isEmpty else {
            pollGeneration = UUID()
            pollTask?.cancel()
            pollTask = nil
            return
        }
        guard pollTask == nil else { return }
        let token = UUID()
        pollGeneration = token
        pollTask = Task { @MainActor [weak self] in
            defer {
                if self?.pollGeneration == token { self?.pollTask = nil }
            }
            while !Task.isCancelled {
                do { try await ContinuousClock().sleep(for: .seconds(Self.pollIntervalSeconds)) } catch { return }
                guard let self, !Task.isCancelled, self.pollGeneration == token, self.isForeground, !self.awaitingMatches.isEmpty else { return }
                await self.refresh()
                self.pruneAwaiting()
                if self.awaitingMatches.isEmpty { return }
            }
        }
    }

    private func pruneAwaiting() {
        let cutoff = nowMs() - Self.awaitingTTLMs
        awaitingMatches = awaitingMatches.filter { $0.value >= cutoff }
    }

    private func saveItems() {
        guard itemsLoaded else { return }
        try? LocalFiles.write(items, to: "notifications.json")
    }

    private func saveAwaiting() {
        guard awaitingLoaded else { return }
        try? LocalFiles.write(awaitingMatches, to: "awaiting-matches.json")
    }

    private func nowMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }
}
