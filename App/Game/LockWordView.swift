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
                    VStack(spacing: 24) {
                        GameHeader(game: game)
                        VStack(spacing: 10) {
                            Image(systemName: "lock.open").font(.system(size: 38, weight: .light)).foregroundStyle(Palette.iris)
                            Text("Harfler açılır, değer azalır.").font(.title3.bold())
                            Text("Her 1,5 saniyede bir ipucu. Ne kadar erken, o kadar puan.")
                                .font(.subheadline).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                        }
                        Surface {
                            VStack(spacing: 16) {
                                Eyebrow(text: "ŞİMDİKİ DEĞERİ")
                                ScoreCounter(value: lock.currentValue, large: true)
                                    .foregroundStyle(Palette.iris)
                                letters(lock.revealedLetters, columns: geometry.size.width > 600 ? lock.length : 6, editable: false)
                            }.frame(maxWidth: .infinity)
                        }
                        VStack(spacing: 12) {
                            Text(game.lockedOut ? "\(max(1, ((lock.lockoutUntilMs ?? 0) - game.nowMs + 999) / 1000)) saniye bekle" : "\(lock.length) harfli tahminin")
                                .font(.subheadline.bold()).foregroundStyle(Color.secondary)
                            letters(game.input, columns: geometry.size.width > 600 ? lock.length : 6, editable: true)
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

    private func letters(_ letters: [Character?], columns: Int, editable: Bool) -> some View {
        VStack(spacing: 8) {
            ForEach(0..<((letters.count + columns - 1) / columns), id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach((row * columns)..<min(letters.count, (row + 1) * columns), id: \.self) { index in
                        LetterTile(letter: letters[index], state: editable || letters[index] == nil ? nil : .correct,
                                   selected: editable && game.cursor == index, index: 0, animated: !game.demo)
                            .frame(maxWidth: 48)
                            .onTapGesture { if editable { game.select(index) } }
                            .accessibilityAction(named: "Bu harfi seç") { if editable { game.select(index) } }
                    }
                }
            }
        }
    }
}
