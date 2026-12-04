import SwiftUI

@MainActor
struct ShareCard: View {
    let score: Int
    @Environment(\.cosmetics) private var cosmetics
    private var minimal: Bool { cosmetics.share == "share.minimal" }

    var body: some View {
        VStack(spacing: 32) {
            Text("HARFSEL").font(.system(size: 28, weight: .heavy, design: .rounded)).tracking(7)
            if !minimal {
                HStack(spacing: 10) {
                    ForEach(Array("harf".enumerated()), id: \.offset) { index, letter in
                        LetterTile(letter: letter, state: index == 1 ? .present : .correct, animated: false)
                    }
                }.frame(width: 280)
            }
            Text("Her harf bir ihtimal.").font(.title3)
            VStack(spacing: 6) {
                Text(score.trFormatted).font(.system(size: 84, weight: .heavy, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1)
                Text("PUAN").font(.headline).tracking(5).foregroundStyle(minimal ? Color(hex: 0x146B51) : Palette.mint)
            }
            Text("Senin kelimelerin, senin rekorun.").font(.subheadline).foregroundStyle(minimal ? Palette.ink.opacity(0.75) : Color.white.opacity(0.7))
        }
        .padding(40)
        .frame(width: 480, height: 600)
        .foregroundStyle(minimal ? Palette.ink : Color.white)
        .background {
            if minimal { Color(hex: 0xF6F4EE) }
            else {
                LinearGradient(colors: [Palette.ink, Color(hex: cosmetics.share == "share.tiles" ? 0x173A36 : 0x24203F)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if cosmetics.share == "share.tiles" {
                    Canvas { context, size in
                        for row in 0..<10 {
                            for column in 0..<8 {
                                let rect = CGRect(x: Double(column) * 64 - 14, y: Double(row) * 64 - 12, width: 56, height: 56)
                                context.stroke(Path(roundedRect: rect, cornerRadius: 10),
                                               with: .color(Palette.mint.opacity(0.12)), lineWidth: 2)
                            }
                        }
                    }
                }
            }
        }
        .fontDesign(.rounded)
        .environment(\.colorScheme, minimal ? .light : .dark)
        .environment(\.locale, Locale(identifier: "tr_TR"))
    }
}
