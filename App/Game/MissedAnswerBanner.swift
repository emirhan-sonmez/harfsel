import SwiftUI
import HarfselKit

@MainActor
struct MissedAnswerBanner: View {
    let answer: String

    var body: some View {
        VStack(spacing: 8) {
            Text("KELİME").font(.caption.weight(.heavy)).tracking(3).foregroundStyle(Color.secondary)
            HStack(spacing: 5) {
                ForEach(Array(answer.enumerated()), id: \.offset) { item in
                    LetterTile(letter: item.element, state: .correct, index: item.offset)
                        .frame(width: 34, height: 34)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
        .transition(.scale(scale: 0.9).combined(with: .opacity))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kelime: \(TurkishText.display(answer))")
    }
}
