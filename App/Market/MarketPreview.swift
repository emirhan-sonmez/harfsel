import SwiftUI

@MainActor
struct MarketPreview: View {
    let item: MarketItem
    var expanded = false
    @Environment(\.cosmetics) private var cosmetics
    @State private var sound: SoundPlayer?
    @State private var celebrationTrigger = 0
    @State private var showDetail = false

    private var preview: Cosmetics { cosmetics.preview(item) }

    private var celebrationSymbol: String {
        switch item.id {
        case "celebration.confetti": "party.popper.fill"
        case "celebration.stars": "star.fill"
        case "celebration.fireworks": "sparkles"
        case "celebration.letters": "textformat.abc"
        case "celebration.aurora": "moon.stars.fill"
        case "celebration.firework_gold": "trophy.fill"
        default: "sparkle"
        }
    }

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
                Button {
                    if expanded { celebrationTrigger += 1 } else { showDetail = true }
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: celebrationSymbol)
                            .font(expanded ? .system(size: 44, weight: .light) : .largeTitle)
                            .foregroundStyle(item.id == "celebration.aurora" ? Palette.mint : Palette.saffron)
                        if expanded { Text("Yeniden oynat").font(.subheadline.bold()) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity).frame(minHeight: 70)
                    .contentShape(Rectangle())
                }
                .buttonStyle(GameKeyStyle())
                .overlay { CelebrationEffect(trigger: celebrationTrigger, large: expanded) }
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
        .sheet(isPresented: $showDetail) {
            CelebrationDetail(item: item)
        }
        .task {
            if expanded && item.kind == .celebration && celebrationTrigger == 0 { celebrationTrigger = 1 }
        }
        .onDisappear { sound?.stop() }
    }
}

@MainActor
private struct CelebrationDetail: View {
    let item: MarketItem
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    MarketPreview(item: item, expanded: true)
                        .frame(height: 240)
                        .background(Palette.iris.opacity(0.08), in: RoundedRectangle(cornerRadius: 24))
                    Text(item.title).font(.title2.bold()).multilineTextAlignment(.center)
                    Text(item.price == 0 ? "Ücretsiz · Her zaman senin" : "\((item.price ?? 0).trFormatted) sikke")
                        .font(.headline).foregroundStyle(Palette.iris)
                    Text("Başardığın anlara kendi rengini kat. Kutlamalar yalnızca görünümü değiştirir.")
                        .font(.subheadline).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                    if reduceMotion {
                        Text("Hareketi Azalt açık · Sakin bir ışıltı gösterilir.")
                            .font(.footnote).foregroundStyle(Color.secondary)
                    }
                }.padding(20).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .background { AppBackground() }
            .navigationTitle("Kutlama önizlemesi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Bitti") { dismiss() } } }
        }
    }
}
