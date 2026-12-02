import SwiftUI

@MainActor
struct MarketPreview: View {
    let item: MarketItem
    @Environment(\.cosmetics) private var cosmetics
    @State private var sound: SoundPlayer?
    @State private var celebrationTrigger = 0

    private var preview: Cosmetics { cosmetics.preview(item) }

    var body: some View {
        Group {
            switch item.kind {
            case .tiles:
                HStack(spacing: 4) {
                    ForEach(Array("harf".enumerated()), id: \.offset) { index, letter in
                        LetterTile(letter: letter, state: index == 0 ? .correct : index == 1 ? .present : nil, animated: false)
                    }
                }.frame(maxWidth: 180).accessibilityHidden(true)
            case .frame:
                PlayerAvatar(nickname: "Harfsel", cosmetics: preview.publicStyle, size: 68)
            case .name:
                PlayerName(nickname: "Harfsel", cosmetics: preview.publicStyle).font(.title3.bold())
                    .accessibilityHidden(true)
            case .bg:
                CosmeticBackdrop().clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(Image(systemName: "sun.horizon.fill").font(.title).foregroundStyle(Color.primary))
                    .accessibilityHidden(true)
            case .sound:
                Button {
                    let player = sound ?? SoundPlayer()
                    sound = player
                    player.cosmetics = preview
                    player.play(.stagePass)
                } label: {
                    Label("Dinle", systemImage: "play.circle.fill").font(.headline).frame(minHeight: 44)
                }
                .accessibilityLabel("\(item.title) sesini dinle")
                .accessibilityHint("Ses ayarı kapalıysa Ayarlar’dan açabilirsin")
            case .celebration:
                Button { celebrationTrigger += 1 } label: {
                    Image(systemName: item.id == "celebration.stars" ? "star.fill" : "sparkles")
                        .font(.largeTitle).foregroundStyle(Palette.saffron).frame(maxWidth: .infinity, minHeight: 70)
                }
                .overlay { CelebrationEffect(trigger: celebrationTrigger) }
                .accessibilityLabel("\(item.title) kutlamasını önizle")
            case .reaction:
                VStack(spacing: 8) {
                    let values = MarketCatalog.reactions[item.id] ?? []
                    ForEach(0..<2, id: \.self) { row in
                        HStack(spacing: 6) {
                            ForEach(Array(values.dropFirst(row * 2).prefix(2)), id: \.self) { value in
                                Text(value).font(.caption.bold()).padding(6)
                                    .background(Palette.iris.opacity(0.1), in: Capsule())
                            }
                        }
                    }
                }
            case .share:
                ShareCard(score: 12480).scaleEffect(0.14).frame(width: 68, height: 84).accessibilityHidden(true)
            }
        }
        .environment(\.cosmetics, preview)
        .onDisappear { sound?.stop() }
    }
}
