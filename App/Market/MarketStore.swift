import Foundation
import Observation
import Network

@MainActor
@Observable
final class MarketStore {
    private(set) var catalog = MarketResponse(coins: 0, items: MarketCatalog.items)
    private(set) var cosmetics = Cosmetics()
    private(set) var loading = false
    private(set) var busy = false
    private(set) var offline = true
    private(set) var message: String?
    private(set) var trophies = 0
    private(set) var rewardToast: String?
    private(set) var storageMessage: String?
    let demo: Bool
    private let api: MarketAPI
    private var deviceID: String?
    private var cacheLoaded = false
    private var receivedCatalog = false
    private var hasCachedCatalog = false
    private var reachable = true
    private var refreshPending = false
    @ObservationIgnored private let monitor = NWPathMonitor()
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    init(demo: Bool, api: MarketAPI? = nil) {
        self.demo = demo
        self.api = api ?? MarketAPI(baseURL: Bundle.main.object(forInfoDictionaryKey: "HarfselAPIBase") as? String)
        if demo {
            catalog.coins = 1840
            trophies = 760
            offline = false
            for index in catalog.items.indices {
                if ["tiles.paper", "frame.leaf", "frame.silver", "name.mint"].contains(catalog.items[index].id) {
                    catalog.items[index].owned = true
                }
            }
            cosmetics.equipped["frame"] = "frame.leaf"
            applyEquipment(cosmetics.equipped)
        } else {
            reloadIfNeeded()
            monitor.pathUpdateHandler = { [weak self] path in
                let connected = path.status == .satisfied
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.reachable = connected
                    if connected { await self.refresh() }
                    else { self.offline = true }
                }
            }
            monitor.start(queue: DispatchQueue(label: "com.emirhansonmez.harfsel.market"))
        }
    }

    var items: [MarketItem] { catalog.items.filter { MarketCatalog.names[$0.id] != nil } }
    var coins: Int { catalog.coins }
    var readOnly: Bool { offline || loading || busy }
    var reactions: [String] {
        items.filter { $0.kind == .reaction && $0.owned }.flatMap { MarketCatalog.reactions[$0.id] ?? [] }
    }

    func reloadIfNeeded() {
        guard !demo else { return }
        if deviceID == nil { deviceID = try? DeviceIdentity.load() }
        guard !cacheLoaded else { return }
        switch LocalFiles.load(MarketResponse.self, from: "market.json") {
        case .loaded(let saved):
            catalog = saved
            hasCachedCatalog = true
            applyEquipment(Dictionary(saved.items.filter(\.equipped).map { ($0.kind.rawValue, $0.id) },
                                      uniquingKeysWith: { _, last in last }))
            cacheLoaded = true
        case .missing: cacheLoaded = true
        case .unreadable: break
        }
        if case .loaded(let profile) = LocalFiles.load(PlayerProfile.self, from: "profile.json") {
            trophies = profile.trophies
            if !hasCachedCatalog {
                catalog.coins = profile.coins
                if let equipped = profile.equipped { applyEquipment(equipped) }
            }
        }
    }

    func refresh() async {
        guard !demo else { return }
        guard !loading, !busy else { refreshPending = true; return }
        reloadIfNeeded()
        guard let deviceID else { message = "Cihaz kimliğine erişilemiyor."; return }
        loading = true
        defer { loading = false; resumeRefresh() }
        do {
            let result = try await api.catalog(deviceID: deviceID)
            let newFrames = result.items.filter { item in
                item.owned && item.leagueTarget != nil && !catalog.items.contains { $0.id == item.id && $0.owned }
            }
            catalog = result
            applyEquipment(Dictionary(result.items.filter(\.equipped).map { ($0.kind.rawValue, $0.id) },
                                      uniquingKeysWith: { _, last in last }))
            receivedCatalog = true
            offline = !reachable
            message = nil
            save()
            if !newFrames.isEmpty { showReward(newFrames.map(\.title).joined(separator: ", ")) }
        } catch { failure(error); offline = true }
    }

    func profileUpdated(_ profile: PlayerProfile) async {
        trophies = profile.trophies
        guard !demo else { return }
        if !busy && !loading {
            catalog.coins = profile.coins
            if !receivedCatalog, let equipped = profile.equipped { applyEquipment(equipped) }
        }
        await refresh()
    }

    func select(_ id: String) async {
        guard !readOnly, let item = items.first(where: { $0.id == id }), item.owned, !item.equipped,
              item.kind != .reaction else { return }
        busy = true
        defer { busy = false; resumeRefresh() }
        do { try await equip(item); message = nil }
        catch { failure(error) }
    }

    func buy(_ id: String) async {
        guard !readOnly, let item = items.first(where: { $0.id == id }), !item.owned, item.leagueTarget == nil else { return }
        busy = true
        defer { busy = false; resumeRefresh() }
        do {
            if demo {
                guard coins >= (item.price ?? 0) else { throw MarketError.response(402, "coins") }
                catalog.coins -= item.price ?? 0
            } else {
                guard let deviceID else { throw MarketError.configuration }
                let purchase = try await api.buy(deviceID: deviceID, itemID: id)
                guard purchase.owned else { throw MarketError.decoding }
                catalog.coins = purchase.coins
            }
            if let index = catalog.items.firstIndex(where: { $0.id == id }) { catalog.items[index].owned = true }
            save()
            if item.kind != .reaction {
                do { try await equip(item) }
                catch { failure(error); message = "Satın alındı. Kullanmak için bağlantı gelince ürüne dokun."; return }
            }
            message = "\(item.title) artık senin."
        } catch {
            failure(error)
            let uncertain: Bool
            switch error {
            case MarketError.response(409, _), MarketError.transport: uncertain = true
            default: uncertain = false
            }
            if uncertain {
                busy = false
                await refresh()
                if items.contains(where: { $0.id == id && $0.owned }) { await select(id) }
            }
        }
    }

    func demoTheme(_ id: String) {
        guard demo, MarketCatalog.items.contains(where: { $0.id == id && $0.kind == .tiles }) else { return }
        cosmetics.equipped["tiles"] = id
        applyEquipment(cosmetics.equipped)
    }

    func reset(deviceID: String?) {
        toastTask?.cancel()
        toastTask = nil
        catalog = MarketResponse(coins: 0, items: MarketCatalog.items)
        cosmetics = Cosmetics()
        loading = false
        busy = false
        message = nil
        trophies = 0
        rewardToast = nil
        storageMessage = nil
        receivedCatalog = false
        hasCachedCatalog = false
        refreshPending = false
        cacheLoaded = true
        self.deviceID = deviceID
    }

    private func equip(_ item: MarketItem) async throws {
        var equipped = cosmetics.equipped
        if demo { equipped[item.kind.rawValue] = item.id }
        else {
            guard let deviceID else { throw MarketError.configuration }
            equipped = try await api.equip(deviceID: deviceID, itemID: item.id).equipped
        }
        applyEquipment(equipped)
        save()
    }

    private func applyEquipment(_ equipped: [String: String]) {
        cosmetics.equipped = MarketCatalog.defaults.merging(equipped) { _, value in value }
        for index in catalog.items.indices {
            let item = catalog.items[index]
            catalog.items[index].equipped = item.kind != .reaction && cosmetics.equipped[item.kind.rawValue] == item.id
            if catalog.items[index].equipped { catalog.items[index].owned = true }
        }
    }

    private func save() {
        guard !demo else { return }
        do {
            try LocalFiles.write(catalog, to: "market.json")
            cacheLoaded = true
            hasCachedCatalog = true
            storageMessage = nil
        } catch { storageMessage = "Çarşı bu cihazda kaydedilemedi. Yeniden açınca bağlantı gerekebilir." }
    }

    private func failure(_ error: any Error) {
        message = (error as? MarketError)?.message ?? "İşlem tamamlanamadı. Yeniden dene."
        if case MarketError.transport = error { offline = true }
    }

    private func resumeRefresh() {
        guard refreshPending, !loading, !busy else { return }
        refreshPending = false
        Task { @MainActor [weak self] in await self?.refresh() }
    }

    private func showReward(_ name: String) {
        rewardToast = "Yeni lig ödülün: \(name)! Çarşıdan kullanabilirsin."
        toastTask?.cancel()
        toastTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            self?.rewardToast = nil
        }
    }
}
