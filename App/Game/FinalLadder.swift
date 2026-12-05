import SwiftUI
import Pow
import HarfselKit

@MainActor
struct FinalLadder: View {
    let state: RunState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(1...4, id: \.self) { level in
                VStack(spacing: 8) {
                    Image(systemName: state.finalLevel >= level ? "checkmark.circle.fill" : (level == 4 ? "sparkles" : "circle"))
                        .font(.title3)
                    Text(level == 4 ? "Süper" : "\(level + 3) harf").font(.caption.bold())
                    Text(Scoring.finalLevelScore(kasa: state.kasa, level: level).trFormatted)
                        .font(.subheadline.bold()).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                    Text(["½ kasa", "1× kasa", "2× kasa", "4× kasa"][level - 1])
                        .font(.caption2).foregroundStyle(Color.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .foregroundStyle(state.finalLevel >= level ? Palette.iris : Color.primary)
                .background(state.finalLevel >= level ? Palette.iris.opacity(0.12) : Palette.surface(scheme),
                            in: RoundedRectangle(cornerRadius: 16))
                .modifier(GameChangeEffect(effect: .shine(duration: 0.5), value: state.finalLevel,
                                           enabled: state.finalLevel == level))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(state.finalLevel >= level ? .isSelected : [])
            }
        }
    }
}

@MainActor
struct FinalChoiceView: View {
    let game: GameController
    private var isSuper: Bool { game.state.phase == .superOffer }
    private var riskScore: Int {
        if isSuper { return Scoring.superScore(currentScore: game.state.finalScore, solved: false) }
        if case .finalChoice(let step) = game.state.phase {
            return Scoring.finalFailScore(kasa: game.state.kasa, failedStep: step + 1)
        }
        return 0
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Capsule().fill(Color.secondary.opacity(0.3)).frame(width: 36, height: 5).accessibilityHidden(true)
                Eyebrow(text: isSuper ? "SON BİR İHTİMAL" : "KARAR SENİN")
                Text(isSuper ? "Süper kelimeye var mısın?" : "Kasayı al ya da devam et.")
                    .font(.title2.bold()).multilineTextAlignment(.center)
                ScoreCounter(value: game.state.finalScore, large: true).foregroundStyle(Palette.iris)
                Text(isSuper ? "7 harf · 5 hak · 60 saniye" : "Süre karar verirken durur. Kalan: \((game.state.finalLadderRemainingMs + 999) / 1000) saniye")
                    .font(.subheadline).foregroundStyle(Color.secondary)
                Text(isSuper
                     ? "Bulursan \(game.state.finalScore * 2) puan. Bulamazsan \(riskScore) puanla bitirirsin."
                     : "Sonraki kelimeyi bulamazsan \(riskScore) puanla bitirirsin.")
                    .font(.subheadline).multilineTextAlignment(.center)
                Button("Kasayı al") { game.send(isSuper ? .superDecline : .bank) }
                    .buttonStyle(PrimaryButtonStyle())
                Button(isSuper ? "Süper kelimeyi dene" : "Devam et") { game.send(isSuper ? .superAccept : .continue) }
                    .font(.headline).frame(minHeight: 48)
            }
            .padding(24).frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .background { AppBackground() }
        .disabled(game.demo)
    }
}
