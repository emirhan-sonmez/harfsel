import SwiftUI
import HarfselKit

@MainActor
struct LockWordView: View {
    let game: GameController
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                if let lock = game.state.lock {
                    let wide = geometry.size.width > 600
                    VStack(spacing: wide ? 24 : 16) {
                        GameHeader(game: game)
                        if wide {
                            VStack(spacing: 10) {
                                Image(systemName: "lock.open").font(.system(size: 38, weight: .light)).foregroundStyle(Palette.iris)
                                Text("Harfler açılır, değer azalır.").font(.title3.bold())
                                Text("Her 1,5 saniyede bir ipucu. Ne kadar erken, o kadar puan.")
                                    .font(.subheadline).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                            }
                        }
                        Surface {
                            VStack(spacing: wide ? 16 : 12) {
                                Eyebrow(text: "ŞİMDİKİ DEĞERİ")
                                ScoreCounter(value: lock.currentValue, large: true)
                                    .foregroundStyle(Palette.iris)
                                Text(game.lockedOut ? "\(max(1, ((lock.lockoutUntilMs ?? 0) - game.nowMs + 999) / 1000)) saniye bekle" : "\(lock.length) harf · açılan harfler hazır yazılı")
                                    .font(.footnote.bold()).foregroundStyle(Color.secondary)
                                letters(lock.revealedLetters, columns: wide ? lock.length : 6)
                            }.frame(maxWidth: .infinity)
                        }
                        Text(game.message).font(.footnote).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                    }
                    .padding(20)
                    .frame(maxWidth: 700)
                    .frame(maxWidth: .infinity)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                TurkishKeyboard(states: [:], enabled: game.acceptsInput,
                                type: game.type, submit: game.submit, delete: game.delete)
                    .padding(12).frame(maxWidth: 700).frame(maxWidth: .infinity)
                    .background(Palette.background(scheme))
            }
        }
    }

    private func letters(_ revealed: [Character?], columns: Int) -> some View {
        VStack(spacing: 8) {
            ForEach(0..<((revealed.count + columns - 1) / columns), id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach((row * columns)..<min(revealed.count, (row + 1) * columns), id: \.self) { index in
                        let typed = game.input.indices.contains(index) ? game.input[index] : nil
                        LetterTile(letter: typed ?? revealed[index], isHint: typed == nil && revealed[index] != nil,
                                   selected: game.cursor == index, index: 0, animated: !game.demo)
                            .frame(maxWidth: 48)
                            .onTapGesture { game.select(index) }
                            .accessibilityAction(named: "Bu harfi seç") { game.select(index) }
                    }
                }
            }
        }
    }
}
