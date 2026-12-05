import Foundation
import HarfselKit

extension GameController {
    func startWhenReady() {
        startTask?.cancel()
        guard !demo, !finished, backgroundAt == nil else { return }
        if clock.now >= origin {
            beginAtOrigin()
        } else {
            let instant = origin
            startTask = Task { @MainActor [weak self] in
                do { try await ContinuousClock().sleep(until: instant) } catch { return }
                guard let self, !Task.isCancelled, self.backgroundAt == nil else { return }
                self.beginAtOrigin()
            }
        }
    }

    private func beginAtOrigin() {
        hasStarted = true
        nowMs = elapsedMs()
        if let deadline = state.deadlineMs, nowMs >= deadline { apply(.timeout(t: nowMs)) }
        scheduleTimers()
        startPulse()
    }

    func scheduleContinue() {
        guard isMatch, let due = continueAtMs, case .stageResult = state.phase else { return }
        let phase = state.phase
        let instant = origin.advanced(by: .milliseconds(due))
        continueTask = Task { @MainActor [weak self] in
            do { try await ContinuousClock().sleep(until: instant) } catch { return }
            guard let self, !Task.isCancelled, self.state.phase == phase else { return }
            self.send(.continue)
        }
    }

    var countdownSeconds: Int {
        let duration = clock.now.duration(to: origin).components
        let milliseconds = Int(duration.seconds) * 1000 + Int(duration.attoseconds / 1_000_000_000_000_000)
        return max(1, (milliseconds + 999) / 1000)
    }

    var progressPhase: String {
        switch state.phase {
        case .stage: return "stage"
        case .lock: return "lock"
        case .stageResult: return "stageResult"
        case .stage3: return "stage3"
        case .finished: return "finished"
        case .finalLadder: return "finalLadder"
        case .finalChoice: return "finalChoice"
        case .superOffer: return "superOffer"
        case .superWord: return "superWord"
        }
    }

    var progressBoard: LiveBoard? {
        guard hasStarted, !finished, !isRevealing else { return nil }
        let typing = input.indices.filter { input[$0] != nil && typedPositions.contains($0) }.count
        if let puzzle = state.puzzle {
            let rows = puzzle.rows.map { row in
                String(row.states.map { state -> Character in
                    switch state {
                    case .correct: return "c"
                    case .present: return "p"
                    case .absent: return "a"
                    case .invalid: return "x"
                    }
                })
            }
            return LiveBoard(len: puzzle.length, rows: rows, typing: typing, lock: false)
        }
        if let lock = state.lock { return LiveBoard(len: lock.length, rows: [], typing: typing, lock: true) }
        return nil
    }

    var stageReached: Int {
        if let stage = state.stageNumber { return stage }
        switch state.phase {
        case .finished(.matchComplete): return 3
        case .finished(.eliminated(let stage)): return stage
        default:
            if state.stageScores.count >= 3, state.stageScores[2] > 0 { return 3 }
            if state.stageScores.count >= 2, state.stageScores[1] > 0 { return 2 }
            return max(1, passedStages.max() ?? 1)
        }
    }
}
