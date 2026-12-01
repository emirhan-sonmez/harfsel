import SwiftUI

@MainActor
struct ShareCard: View {
    let score: Int

    var body: some View {
        VStack(spacing: 32) {
            Text("HARFSEL").font(.system(size: 28, weight: .heavy, design: .rounded)).tracking(7)
            HStack(spacing: 10) {
                ForEach(Array("harf".enumerated()), id: \.offset) { index, letter in
                    LetterTile(letter: letter, state: index == 1 ? .present : .correct, animated: false)
                }
            }.frame(width: 280)
            Text("Her harf bir ihtimal.").font(.title3)
            VStack(spacing: 6) {
                Text(score.trFormatted).font(.system(size: 84, weight: .heavy, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1)
                Text("PUAN").font(.headline).tracking(5).foregroundStyle(Palette.mint)
            }
            Text("Senin kelimelerin, senin rekorun.").font(.subheadline).foregroundStyle(Color.white.opacity(0.7))
        }
        .padding(40)
        .frame(width: 480, height: 600)
        .foregroundStyle(Color.white)
        .background {
            LinearGradient(colors: [Palette.ink, Color(hex: 0x24203F)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .fontDesign(.rounded)
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "tr_TR"))
    }
}
