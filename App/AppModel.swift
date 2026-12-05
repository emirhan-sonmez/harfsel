import SwiftUI
import Observation
import HarfselKit

enum AppRoute: Hashable {
    case howto, leaderboard, settings, about, market, notifications, notification(String)
}

@MainActor
@Observable
final class AppModel {
    let demo: Bool
    let demoScreen: String
    let stats: StatsStore
    let leaderboard: LeaderboardStore
    let multiplayer: MatchmakingStore
    let notifications: NotificationsStore
    let market: MarketStore
    let moderation: ModerationStore
    var game: GameController?
    var path: [AppRoute] = []
    var bankError: String?
    private var bank: WordBank?
    @ObservationIgnored private var backgroundAt: ContinuousClock.Instant?

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        demo = arguments.contains("-demo")
        if let index = arguments.firstIndex(of: "-screen"), arguments.indices.contains(index + 1) {
            demoScreen = arguments[index + 1]
        } else { demoScreen = "home" }
        stats = StatsStore(demo: demo)
        leaderboard = LeaderboardStore(demo: demo)
        multiplayer = MatchmakingStore(demo: demo)
        notifications = NotificationsStore(demo: demo, api: multiplayer.api)
        market = MarketStore(demo: demo)
        moderation = ModerationStore(demo: demo)
        if demo, let index = arguments.firstIndex(of: "-theme"), arguments.indices.contains(index + 1) {
            market.demoTheme(arguments[index + 1])
        }
        if demo {
            bank = DemoRun.bank
            switch demoScreen {
            case "home": break
            case "market", "market-frames", "market-celebrations": path = [.market]
            case "howto": path = [.howto]
            case "leaderboard": path = [.leaderboard]
            case "settings": path = [.settings]
            case "about": path = [.about]
            case "notifications": path = [.notifications]
            case "lobby", "countdown", "match", "match-finished", "match-result":
                multiplayer.configureDemo(screen: demoScreen)
                if demoScreen != "lobby" {
                    game = GameController(bank: DemoRun.bank, demo: DemoRun.make(screen: demoScreen))
                    if demoScreen == "countdown" { game?.hasStarted = false }
                }
            default: game = GameController(bank: DemoRun.bank, demo: DemoRun.make(screen: demoScreen))
            }
        } else { loadBank() }
        game?.sounds.cosmetics = market.cosmetics
        if let pid = multiplayer.profile?.playerId { moderation.selfPlayerId = pid }
        multiplayer.onProfile = { [weak self] profile in
            if let pid = profile.playerId { self?.moderation.selfPlayerId = pid }
            await self?.market.profileUpdated(profile)
        }
        multiplayer.onSelfPlayerId = { [weak self] pid in self?.moderation.selfPlayerId = pid }
        leaderboard.onSelfPlayerId = { [weak self] pid in self?.moderation.selfPlayerId = pid }
        multiplayer.isPlayerBlocked = { [weak self] pid in self?.moderation.isBlocked(playerId: pid) ?? false }
        multiplayer.onMatch = { [weak self] match, origin in self?.startMatch(match, origin: origin) }
        multiplayer.onFinishSubmitted = { [weak self] matchID in await self?.notifications.trackSubmittedMatch(matchID) }
        multiplayer.onFinalResult = { [weak self] matchID in self?.notifications.resolveMatch(matchID) }
        notifications.activeMatchID = { [weak self] in
            guard let self, self.game?.isMatch == true else { return nil }
            return self.multiplayer.match?.matchId
        }
        notifications.onNewResult = { [weak self] in await self?.multiplayer.refreshProfile() }
    }

    func loadBank() {
        do {
            let loaded = try WordBank.bundled()
            guard loaded.supportsStandardRun else { throw WordBankError.noWordListsFound }
            bank = loaded
            bankError = nil
        } catch {
            bank = nil
            bankError = "Kelime listeleri yüklenemedi"
        }
    }

    func play() {
        if demo {
            game = GameController(bank: DemoRun.bank, demo: DemoRun.make(screen: "stage1"))
            game?.sounds.cosmetics = market.cosmetics
            return
        }
        guard let bank else { loadBank(); return }
        let next = GameController(bank: bank)
        next.sounds.cosmetics = market.cosmetics
        next.onFinish = { [weak self] finished in
            guard let self else { return }
            finished.isNewRecord = !finished.forfeited && finished.score > self.stats.value.bestScore
            self.stats.record(score: finished.score)
        }
        next.onMilestone = { [weak self] stages, reachedFinal in
            self?.stats.recordMilestones(stages: stages, reachedFinal: reachedFinal)
        }
        game?.stopTasks()
        game?.sounds.stop()
        stats.startRun()
        UserDefaults.standard.set("solo", forKey: "lastMode")
        game = next
        next.start()
    }

    func home() {
        game?.forfeit()
        game?.stopTasks()
        game?.sounds.stop()
        game = nil
        multiplayer.dismiss()
    }

    func race(nickname: String) {
        guard demo || bank != nil else { loadBank(); return }
        guard !multiplayer.joining, !multiplayer.leaving else { return }
        game?.stopTasks()
        game?.sounds.stop()
        multiplayer.presented = true
        game = nil
        Task { await multiplayer.join(nickname: nickname) }
    }

    private func startMatch(_ match: MatchInfo, origin: ContinuousClock.Instant) {
        UserDefaults.standard.set("match", forKey: "lastMode")
        guard let bank else { return }
        let next = GameController(bank: bank, seed: match.seed, mode: .match)
        next.sounds.cosmetics = market.cosmetics
        next.onFinish = { [weak self] game in self?.multiplayer.finish(game) }
        game?.stopTasks()
        game?.sounds.stop()
        game = next
        next.start(origin: origin)
        if let backgroundAt {
            next.enterBackground()
            next.backgroundAt = backgroundAt
        }
        multiplayer.track(next)
    }

    func openNotification(_ item: InboxNotification) {
        notifications.dismissBanner()
        if let activeGame = game, !activeGame.finished { return }
        if game != nil || multiplayer.presented { home() }
        path = [.notifications, .notification(item.id)]
    }

    func deleteAllData() async -> String? {
        guard !demo else { return "Demo modunda veriler silinmez." }
        do {
            try await leaderboard.deleteServerData()
        } catch APIError.response(429) {
            return "Çok fazla silme isteği gönderildi. Biraz sonra yeniden dene."
        } catch {
            return "Sunucuya ulaşılamadı. İnternet bağlantını kontrol edip yeniden dene."
        }
        home()
        do {
            try LocalFiles.deleteAll()
        } catch {}
        for key in ["nickname", "lastMode", "sound", "haptics", "colourBlind"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        let newID = try? DeviceIdentity.reset()
        stats.reset()
        leaderboard.reset(deviceID: newID)
        multiplayer.reset(deviceID: newID)
        market.reset(deviceID: newID)
        moderation.reset(deviceID: newID)
        notifications.reset(deviceID: newID)
        path = []
        return nil
    }

    func sceneChanged(_ phase: ScenePhase) {
        guard !demo else { return }
        if phase == .background {
            backgroundAt = .now
            game?.enterBackground()
            notifications.setForeground(false)
        }
        if phase == .active {
            backgroundAt = nil
            stats.reloadIfNeeded()
            leaderboard.reloadIfNeeded()
            moderation.reloadIfNeeded()
            multiplayer.activate()
            notifications.setForeground(true)
            game?.enterForeground()
            Task { await leaderboard.retryPending() }
            Task { await multiplayer.refreshProfile() }
            Task { await notifications.refresh() }
        }
    }
}
