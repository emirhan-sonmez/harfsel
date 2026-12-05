import Foundation
import UIKit
import HarfselKit

extension GameController {
    func clearReveal() {
        revealTask?.cancel()
        revealTask = nil
        completedPuzzle = nil
        isRevealing = false
    }

    func handleFeedback(old: RunState, event: RunEvent) {
        if case .timeout = event.kind {
            clearReveal()
        } else if old.phase != state.phase {
            clearReveal()
        }
        if old.lock == nil, state.lock != nil {
            message = "Harfler açıldıkça değer azalır. Erken bil, çok kazan."
        }
        if let previous = old.lock, let current = state.lock,
           current.revealedLetters.compactMap({ $0 }).count > previous.revealedLetters.compactMap({ $0 }).count {
            lockRevealTrigger += 1
            sounds.play(.present)
        }
        switch state.lastFeedback {
        case .invalidWord:
            message = "Sözlükte yok · bir hak gitti"
            shakingRow = old.puzzle?.rows.count
            invalidTrigger += 1
            sounds.play(.wrong)
            if old.puzzle?.answer != state.puzzle?.answer || old.phase != state.phase {
                retainGuess(old: old, event: event)
            }
        case .wrongLock:
            message = "Bu değil. 2 saniye sonra yeniden dene."
            invalidTrigger += 1
            sounds.play(.wrong)
            resetInput()
        case .lockLockedOut:
            message = "Biraz bekle, sonra yeniden dene."
        case .wordSolved(let points):
            largeCelebration = state.phase == .finished(.superWon)
            message = "+\(points) puan · Harika buldun!"
            successTrigger += 1
            sounds.play(state.phase == .finished(.superWon) ? .superWin : .correct)
            retainGuess(old: old, event: event)
        case .lockSolved(let points):
            largeCelebration = true
            message = "+\(points) puan · Harika buldun!"
            successTrigger += 1
            sounds.play(.correct)
        case .wordFailed(let answer):
            message = "Kelime: \(TurkishText.display(answer))"
            shakingRow = old.puzzle?.rows.count
            if case .guess(let text) = event.kind, let puzzle = old.puzzle,
               !bank.isValidGuess(text, length: puzzle.length) {
                message = "Sözlükte yok · bir hak gitti · \(message)"
            }
            invalidTrigger += 1
            sounds.play(.fail)
            retainGuess(old: old, event: event)
            showMissed(answer, at: event.t)
        case .lockFailed(let answer):
            message = "Kelime: \(TurkishText.display(answer))"
            invalidTrigger += 1
            sounds.play(.fail)
        case .wordSkipped(let answer):
            message = "Pas · \(TurkishText.display(answer)) · −5 saniye"
            sounds.play(.wrong)
        case .guessEvaluated:
            message = "İpuçlarını takip et."
            keyTrigger += 1
            sounds.play(state.puzzle?.rows.last?.states.contains(.correct) == true ? .correct : .present)
        case .none, .ignored: break
        }
        if state.lastFeedback != .none && state.lastFeedback != .ignored && state.lastFeedback != .lockLockedOut {
            UIAccessibility.post(notification: .announcement, argument: message)
        }
        if old.phase != state.phase {
            if case .stageResult(_, let passed) = state.phase {
                sounds.play(passed || isMatch ? .stagePass : .fail)
                if passed || isMatch { largeCelebration = true; successTrigger += 1 }
            }
            if case .bank = event.kind { sounds.play(.bank) }
            if case .superDecline = event.kind { sounds.play(.bank) }
        }
    }

    private func showMissed(_ answer: String, at t: Int) {
        missedAnswer = answer
        missedTask?.cancel()
        let duration = max(2000, gapEnd(after: t) - t)
        missedTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(duration)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.missedAnswer = nil
        }
    }

    private func gapEnd(after t: Int) -> Int {
        guard case .stage = state.phase, let puzzle = state.puzzle else { return t }
        return puzzle.wordStartMs
    }

    private func retainGuess(old: RunState, event: RunEvent) {
        guard let puzzle = old.puzzle else { return }
        var rows = puzzle.rows
        if case .guess(let text) = event.kind {
            guard text.count == puzzle.length, event.t < (old.deadlineMs ?? Int.max) else { return }
            let states: [LetterState] = bank.isValidGuess(text, length: puzzle.length)
                ? Evaluator.evaluate(guess: text, answer: puzzle.answer)
                : Array(repeating: .invalid, count: puzzle.length)
            rows.append(GuessRow(word: text, states: states))
        } else if case .timeout = event.kind {
            guard gapEnd(after: event.t) > event.t else { return }
        } else {
            return
        }
        let snapshot = WordPuzzleState(answer: puzzle.answer, rows: rows,
                                       hintRow: puzzle.hintRow, attemptsLeft: max(0, puzzle.attemptsLeft - 1),
                                       wordStartMs: puzzle.wordStartMs, wordTimeMs: puzzle.wordTimeMs,
                                       wordDeadlineMs: puzzle.wordDeadlineMs)
        completedPuzzle = CompletedPuzzle(state: old, puzzle: snapshot)
        isRevealing = true
        revealTask?.cancel()
        let duration = max(max(550, puzzle.length * 85 + 280), gapEnd(after: event.t) - event.t)
        revealTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(duration)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.completedPuzzle = nil
            self.isRevealing = false
            self.revealTask = nil
        }
    }
}
