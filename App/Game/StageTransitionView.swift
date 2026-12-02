import SwiftUI
import HarfselKit

@MainActor
struct StageTransitionView: View {
    let game: GameController
    let stage: Int
    let passed: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                Spacer(minLength: 24)
                Image(systemName: passed ? "checkmark.seal" : "leaf")
                    .font(.system(size: 76, weight: .light)).foregroundStyle(Palette.iris)
                Eyebrow(text: passed ? "ETAP \(stage) TAMAMLANDI" : "ELENDİN")
                Text(passed ? "Güzel gidiyorsun." : "Her oyun yeni bir başlangıç.")
                    .font(.largeTitle.bold()).multilineTextAlignment(.center)
                Text(subtitle).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                Surface {
                    VStack(spacing: 20) {
                        HStack {
                            Text("Bu etap").foregroundStyle(Color.secondary)
                            Spacer()
                            ScoreCounter(value: game.state.stageScores[stage - 1])
                        }
                        if stage < 3 {
                            StageProgress(score: game.state.stageScores[stage - 1],
                                          threshold: GameConfig.standard.stageThreshold(stage: stage))
                        }
                        Divider()
                        HStack { Text("Toplam kasa").bold(); Spacer(); ScoreCounter(value: game.state.kasa) }
                    }
                }
                if let revealedAnswer {
                    Text(revealedAnswer).font(.subheadline).foregroundStyle(Color.secondary)
                }
                Button(passed ? (stage == 3 ? "Finale geç" : "Devam et") : "Sonucu gör") { game.send(.continue) }
                    .buttonStyle(PrimaryButtonStyle()).disabled(game.demo)
                Spacer(minLength: 24)
            }.padding(24).frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
    }

    private var revealedAnswer: String? {
        switch game.state.lastFeedback {
        case .lockFailed(let answer): return "Kilit kelime: \(TurkishText.display(answer))"
        case .wordFailed(let answer), .wordSkipped(let answer): return "Son kelime: \(TurkishText.display(answer))"
        default: return nil
        }
    }

    private var subtitle: String {
        if !passed { return "Bu kez etap hedefi tutmadı. Bir sonraki oyunda yeniden dene." }
        if stage == 1 { return "Sırada beş harfli kelimeler var. Kasanı büyütmeye devam et." }
        if stage == 2 { return "Şimdi zamana karşı: 120 saniye, bulabildiğin kadar kelime." }
        return "Kasan hazır. Finalde ne kadar ileri gideceğin sana bağlı."
    }
}
