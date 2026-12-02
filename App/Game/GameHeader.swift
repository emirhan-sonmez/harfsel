import SwiftUI
import HarfselKit

@MainActor
struct GameHeader: View {
    let game: GameController
    private var state: RunState { game.visibleState }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Eyebrow(text: state.stageNumber.map { "ETAP \($0)" } ?? "BÜYÜK FİNAL")
                    Text(state.title).font(.title2.bold())
                    if case .stage(let stage) = state.phase {
                        Text("Kelime \(state.wordIndex + 1) / \(GameConfig.standard.stageWordCount(stage: stage)) · \(state.puzzle?.length ?? 4) harf")
                            .font(.subheadline).foregroundStyle(Color.secondary)
                    } else if case .stage3 = state.phase {
                        Text("Her kelimede yeni bir şans").font(.subheadline).foregroundStyle(Color.secondary)
                    }
                }
                Spacer(minLength: 4)
                if game.state.deadlineMs != nil {
                    TimerRing(remainingMs: game.remainingMs, totalMs: totalTime)
                }
            }
            if let stage = state.stageNumber, stage <= 2, !game.isMatch {
                StageProgress(score: game.state.stageScores[stage - 1], threshold: GameConfig.standard.stageThreshold(stage: stage))
            }
        }
    }

    private var totalTime: Int {
        if let lock = game.state.lock {
            return GameConfig.standard.lockClueMs + lock.length * GameConfig.standard.lockRevealIntervalMs
        }
        return game.state.puzzle?.wordTimeMs ?? GameConfig.standard.finalLadderTimeMs
    }
}
