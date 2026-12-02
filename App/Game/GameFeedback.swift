import Foundation
import UIKit
import HarfselKit

extension GameController {
    func rejectInvalidWord() {
        message = "Sözlükte yok"
        invalidTrigger += 1
        sounds.play(.wrong)
        UIAccessibility.post(notification: .announcement, argument: message)
    }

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
        switch state.lastFeedback {
        case .invalidWord:
            message = "Sözlükte yok"
            invalidTrigger += 1
            sounds.play(.wrong)
        case .wrongLock:
            message = "Bu değil. 2 saniye sonra yeniden dene."
            invalidTrigger += 1
            sounds.play(.wrong)
            resetInput()
        case .lockLockedOut:
            message = "Biraz bekle, sonra yeniden dene."
        case .wordSolved(let points):
            message = "+\(points) puan · Harika buldun!"
            successTrigger += 1
            sounds.play(state.phase == .finished(.superWon) ? .superWin : .correct)
            retainGuess(old: old, event: event)
        case .lockSolved(let points):
            message = "+\(points) puan · Harika buldun!"
            successTrigger += 1
            sounds.play(.correct)
        case .wordFailed(let answer):
            message = "Kelime: \(TurkishText.display(answer))"
            invalidTrigger += 1
            sounds.play(.fail)
            retainGuess(old: old, event: event)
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
            if case .stageResult(_, let passed) = state.phase { sounds.play(passed || isMatch ? .stagePass : .fail) }
            if case .bank = event.kind { sounds.play(.bank) }
            if case .superDecline = event.kind { sounds.play(.bank) }
        }
    }

    private func retainGuess(old: RunState, event: RunEvent) {
        guard old.phase == state.phase,
              let puzzle = old.puzzle, case .guess(let text) = event.kind,
              bank.isValidGuess(text, length: puzzle.length),
              event.t < (old.deadlineMs ?? Int.max) else { return }
        let row = GuessRow(word: text, states: Evaluator.evaluate(guess: text, answer: puzzle.answer))
        let snapshot = WordPuzzleState(answer: puzzle.answer, rows: puzzle.rows + [row],
                                       hintRow: puzzle.hintRow, attemptsLeft: max(0, puzzle.attemptsLeft - 1),
                                       wordStartMs: puzzle.wordStartMs, wordTimeMs: puzzle.wordTimeMs,
                                       wordDeadlineMs: puzzle.wordDeadlineMs)
        completedPuzzle = CompletedPuzzle(state: old, puzzle: snapshot)
        isRevealing = true
        revealTask?.cancel()
        revealTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(550)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.completedPuzzle = nil
            self.isRevealing = false
            self.revealTask = nil
        }
    }
}
