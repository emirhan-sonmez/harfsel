import SwiftUI
import Pow
import HarfselKit

@MainActor
struct LockWordView: View {
    let game: GameController
    @Environment(\.cosmetics) private var cosmetics
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                if let lock = game.state.lock {
                    let wide = geometry.size.width > 600
                    VStack(spacing: wide ? 24 : 12) {
                        GameHeader(game: game)
                        if let answer = game.missedAnswer { MissedAnswerBanner(answer: answer) }
                        VStack(spacing: 5) {
                            Eyebrow(text: "İpucu")
                            Text(LockClues.clue(for: lock.answer, demo: game.demo))
                                .font(.title3.bold()).lineLimit(2)
                                .multilineTextAlignment(.center)
                                .accessibilityLabel(LockClues.clue(for: lock.answer, demo: game.demo))
                        }
                        VStack(spacing: wide ? 16 : 8) {
                            if wide {
                                Eyebrow(text: "ŞİMDİKİ DEĞERİ")
                                ScoreCounter(value: lock.currentValue, large: true).foregroundStyle(Palette.iris)
                            } else {
                                HStack {
                                    Eyebrow(text: "ŞİMDİKİ DEĞERİ")
                                    Spacer()
                                    ScoreCounter(value: lock.currentValue).foregroundStyle(Palette.iris)
                                }
                            }
                            Text(status(startTimeMs: lock.startTimeMs, length: lock.length))
                                .font(.footnote.bold()).foregroundStyle(Color.secondary)
                                .multilineTextAlignment(.center)
                            letters(lock.revealedLetters, columns: wide ? lock.length : 6, tileWidth: wide ? 48 : 40)
                                .modifier(GameChangeEffect(effect: .shake, value: game.invalidTrigger, enabled: !game.demo))
                        }
                        .frame(maxWidth: .infinity).padding(wide ? 20 : 12)
                        .background(Palette.surface(scheme), in: RoundedRectangle(cornerRadius: 20))
                        if game.lockedOut || game.message == "Tüm harfleri tamamla." {
                            Text(game.message).font(.footnote).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, wide ? 20 : 12)
                    .frame(maxWidth: 700)
                    .frame(maxWidth: .infinity)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                TurkishKeyboard(states: [:], enabled: game.acceptsInput,
                                type: game.type, submit: game.submit, delete: game.delete)
                    .padding(12).frame(maxWidth: 700).frame(maxWidth: .infinity)
                    .background(cosmetics.backgroundColors(scheme)[0])
            }
        }
    }

    private func status(startTimeMs: Int, length: Int) -> String {
        let seconds = (max(0, startTimeMs - game.nowMs) + 999) / 1000
        if seconds > 0 { return "Harfler \(seconds) sn sonra açılmaya başlıyor" }
        if game.lockedOut {
            return "\(max(1, ((game.state.lock?.lockoutUntilMs ?? 0) - game.nowMs + 999) / 1000)) saniye bekle"
        }
        return "\(length) harf · açılan harfler hazır yazılı"
    }

    private func letters(_ revealed: [Character?], columns: Int, tileWidth: CGFloat) -> some View {
        VStack(spacing: 8) {
            ForEach(0..<((revealed.count + columns - 1) / columns), id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach((row * columns)..<min(revealed.count, (row + 1) * columns), id: \.self) { index in
                        let typed = game.input.indices.contains(index) ? game.input[index] : nil
                        LetterTile(letter: typed ?? revealed[index],
                                   isHint: !game.typedPositions.contains(index) && revealed[index] != nil,
                                   selected: game.cursor == index, index: 0, animated: !game.demo,
                                   revealLetter: revealed[index])
                            .frame(maxWidth: tileWidth)
                            .onTapGesture { game.select(index) }
                            .accessibilityAction(named: "Bu harfi seç") { game.select(index) }
                    }
                }
            }
        }
    }
}
