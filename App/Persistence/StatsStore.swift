import Foundation
import Observation

struct PlayerStats: Codable, Sendable {
    let bestScore: Int
    let runs: Int
    let stage1Passes: Int
    let stage2Passes: Int
    let finalsReached: Int

    static let empty = PlayerStats(bestScore: 0, runs: 0, stage1Passes: 0, stage2Passes: 0, finalsReached: 0)
}

@MainActor
@Observable
final class StatsStore {
    private(set) var value: PlayerStats
    private(set) var saveError: String?
    private let demo: Bool
    private var loaded: Bool

    init(demo: Bool) {
        self.demo = demo
        if demo {
            value = PlayerStats(bestScore: 12480, runs: 24, stage1Passes: 20, stage2Passes: 16, finalsReached: 16)
            loaded = true
        } else {
            value = .empty
            loaded = false
            reloadIfNeeded()
        }
    }

    func reloadIfNeeded() {
        guard !demo, !loaded else { return }
        switch LocalFiles.load(PlayerStats.self, from: "stats.json") {
        case .loaded(let stored):
            value = stored
            loaded = true
            saveError = nil
        case .missing:
            value = .empty
            loaded = true
            saveError = nil
        case .unreadable:
            loaded = false
        }
    }

    func startRun() {
        guard !demo else { return }
        reloadIfNeeded()
        guard loaded else {
            saveError = "İstatistikler bu cihazda okunamadı."
            return
        }
        value = PlayerStats(bestScore: value.bestScore, runs: value.runs + 1,
                            stage1Passes: value.stage1Passes, stage2Passes: value.stage2Passes,
                            finalsReached: value.finalsReached)
        save()
    }

    func recordMilestones(stages: Set<Int>, reachedFinal: Bool) {
        guard !demo else { return }
        reloadIfNeeded()
        guard loaded else {
            saveError = "İstatistikler bu cihazda okunamadı."
            return
        }
        value = PlayerStats(bestScore: value.bestScore, runs: value.runs,
                            stage1Passes: value.stage1Passes + (stages.contains(1) ? 1 : 0),
                            stage2Passes: value.stage2Passes + (stages.contains(2) ? 1 : 0),
                            finalsReached: value.finalsReached + (reachedFinal ? 1 : 0))
        save()
    }

    func record(score: Int) {
        guard !demo else { return }
        reloadIfNeeded()
        guard loaded else {
            saveError = "İstatistikler bu cihazda okunamadı."
            return
        }
        value = PlayerStats(bestScore: max(value.bestScore, score), runs: value.runs,
                            stage1Passes: value.stage1Passes, stage2Passes: value.stage2Passes,
                            finalsReached: value.finalsReached)
        save()
    }

    func reset() {
        value = .empty
        saveError = nil
        loaded = true
    }

    private func save() {
        guard loaded else {
            saveError = "İstatistikler bu cihazda okunamadı."
            return
        }
        do {
            try LocalFiles.write(value, to: "stats.json")
            saveError = nil
        } catch {
            saveError = "İstatistikler bu cihazda kaydedilemedi."
        }
    }
}
