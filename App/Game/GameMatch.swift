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
}
