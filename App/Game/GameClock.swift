import Foundation
import HarfselKit

extension GameController {
    func elapsedMs() -> Int {
        let elapsed = origin.duration(to: clock.now).components
        return max(state.lastEventTimeMs, Int(elapsed.seconds) * 1000 + Int(elapsed.attoseconds / 1_000_000_000_000_000))
    }

    func scheduleTimers() {
        deadlineTask?.cancel()
        lockTask?.cancel()
        continueTask?.cancel()
        guard hasStarted, !demo, !finished, backgroundAt == nil else { return }
        scheduleContinue()
        if let deadline = state.deadlineMs {
            let instant = origin.advanced(by: .milliseconds(deadline))
            deadlineTask = Task { @MainActor [weak self] in
                do { try await ContinuousClock().sleep(until: instant) } catch { return }
                guard let self, !Task.isCancelled else { return }
                self.apply(.timeout(t: max(deadline, self.elapsedMs())))
            }
        }
        if case .lock = state.phase {
            lockTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
                    guard let self, !Task.isCancelled, self.backgroundAt == nil else { return }
                    guard case .lock = self.state.phase else { return }
                    self.send(.lockTick)
                }
            }
        }
    }

    func startPulse() {
        pulseTask?.cancel()
        guard !demo, !finished else { return }
        pulseTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                guard let self, !Task.isCancelled else { return }
                let previous = (self.remainingMs + 999) / 1000
                self.nowMs = self.elapsedMs()
                let current = (self.remainingMs + 999) / 1000
                if current != previous, current > 0, current <= 10 { self.sounds.play(.tick) }
            }
        }
    }

    func enterBackground() {
        guard !demo, !finished, backgroundAt == nil else { return }
        backgroundAt = clock.now
        stopTasks()
        completedPuzzle = nil
        isRevealing = false
        sounds.stop()
    }

    func enterForeground() {
        guard !demo, !finished, let leftAt = backgroundAt else { return }
        backgroundAt = nil
        if leftAt.duration(to: clock.now) >= .seconds(30) {
            forfeit()
            return
        }
        if !hasStarted { startWhenReady(); return }
        nowMs = elapsedMs()
        if let deadline = state.deadlineMs, nowMs >= deadline { apply(.timeout(t: nowMs)) }
        if case .lock = state.phase { send(.lockTick) }
        scheduleTimers()
        startPulse()
    }

    func stopTimers() {
        deadlineTask?.cancel()
        lockTask?.cancel()
        pulseTask?.cancel()
        startTask?.cancel()
        continueTask?.cancel()
        deadlineTask = nil
        lockTask = nil
        pulseTask = nil
        startTask = nil
        continueTask = nil
    }

    func stopTasks() {
        stopTimers()
        revealTask?.cancel()
        revealTask = nil
    }
}
