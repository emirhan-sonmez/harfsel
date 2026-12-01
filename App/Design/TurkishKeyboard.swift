import SwiftUI
import HarfselKit

@MainActor
struct TurkishKeyboard: View {
    let states: [Character: LetterState]
    let enabled: Bool
    let type: (String) -> Void
    let submit: () -> Void
    let delete: () -> Void
    @Environment(\.colorScheme) private var scheme
    @AppStorage("colourBlind") private var colourBlind = false
    private let rows = [Array("ertyuıopğü"), Array("asdfghjklşi"), Array("zcvbnmöç")]

    var body: some View {
        VStack(spacing: 7) {
            ForEach(0..<rows.count, id: \.self) { row in
                HStack(spacing: 4) {
                    if row == 2 { actionKey("return", label: "Tahmini gönder", action: submit) }
                    ForEach(rows[row], id: \.self) { letter in
                        Button { type(String(letter)) } label: {
                            VStack(spacing: 2) {
                                Text(TurkishText.display(String(letter)))
                                    .font(.system(size: 18, weight: .bold, design: .rounded))
                                if colourBlind, let state = states[letter] {
                                    Image(systemName: state.symbol).font(.system(size: 6, weight: .heavy))
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .foregroundStyle(states[letter] == nil ? Color.primary : Palette.letterInk(states[letter], scheme: scheme))
                            .background(fill(for: letter), in: RoundedRectangle(cornerRadius: 9))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(label(for: letter))
                    }
                    if row == 2 { actionKey("delete.left", label: "Son harfi sil", action: delete) }
                }
            }
        }
        .disabled(!enabled)
        .accessibilityLabel("Türkçe klavye")
    }

    private func fill(for letter: Character) -> Color {
        states[letter].map { Palette.letter($0, scheme: scheme, accessible: colourBlind) }
            ?? Palette.surface(scheme)
    }

    private func label(for letter: Character) -> String {
        let title = TurkishText.display(String(letter))
        return states[letter].map { "\(title), \($0.accessibilityName)" } ?? title
    }

    private func actionKey(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 20, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(Palette.iris)
                .background(Palette.iris.opacity(0.13), in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
