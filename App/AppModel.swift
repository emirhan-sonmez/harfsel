import SwiftUI
import Observation
import HarfselKit

enum AppRoute: Hashable {
    case howto, leaderboard, settings, about
}

@MainActor
@Observable
final class AppModel {
    let demo: Bool
    let demoScreen: String
    let stats: StatsStore
    let leaderboard: LeaderboardStore
    var game: GameController?
    var path: [AppRoute] = []
    var bankError: String?
    private var bank: WordBank?

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        demo = arguments.contains("-demo")
        if let index = arguments.firstIndex(of: "-screen"), arguments.indices.contains(index + 1) {
            demoScreen = arguments[index + 1]
        } else { demoScreen = "home" }
        stats = StatsStore(demo: demo)
        leaderboard = LeaderboardStore(demo: demo)
        if demo {
            bank = DemoRun.bank
            switch demoScreen {
            case "home": break
            case "howto": path = [.howto]
            case "leaderboard": path = [.leaderboard]
            case "settings": path = [.settings]
            case "about": path = [.about]
            default: game = GameController(bank: DemoRun.bank, demo: DemoRun.make(screen: demoScreen))
            }
        } else { loadBank() }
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
            return
        }
        guard let bank else { loadBank(); return }
        let next = GameController(bank: bank)
        next.onFinish = { [weak self] finished in
            self?.stats.record(score: finished.score)
        }
        next.onMilestone = { [weak self] stages, reachedFinal in
            self?.stats.recordMilestones(stages: stages, reachedFinal: reachedFinal)
        }
        game?.stopTasks()
        game?.sounds.stop()
        stats.startRun()
        game = next
        next.start()
    }

    func home() {
        game?.forfeit()
        game?.stopTasks()
        game?.sounds.stop()
        game = nil
    }

    func sceneChanged(_ phase: ScenePhase) {
        guard !demo else { return }
        if phase == .background { game?.enterBackground() }
        if phase == .active {
            stats.reloadIfNeeded()
            leaderboard.reloadIfNeeded()
            game?.enterForeground()
            Task { await leaderboard.retryPending() }
        }
    }
}
