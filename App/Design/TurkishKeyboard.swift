import SwiftUI
import HarfselKit

@MainActor
struct TurkishKeyboard: View {
    let states: [Character: LetterState]
    let enabled: Bool
    let type: (String) -> Void
    let submit: () -> Void
    let delete: () -> Void
    @Environment(\.cosmetics) private var cosmetics
    @Environment(\.colorScheme) private var scheme
    @AppStorage("colourBlind") private var colourBlind = false
    private let rows = [Array("qwertyuıopğü"), Array("asdfghjklşi"), Array("zxcvbnmöç")]
    private let unavailable: Set<Character> = ["q", "w", "x"]
    private let gap: CGFloat = 5
    private let rowGap: CGFloat = 8
    private let keyHeight: CGFloat = 46

    var body: some View {
        GeometryReader { geometry in
            let unit = (geometry.size.width - gap * 11) / 12
            VStack(spacing: rowGap) {
                letterRow(rows[0], unit: unit)
                letterRow(rows[1], unit: unit)
                HStack(spacing: gap) {
                    actionKey("return", label: "Tahmini gönder", width: sideWidth(unit: unit), action: submit)
                    letterRow(rows[2], unit: unit)
                    actionKey("delete.left", label: "Son harfi sil", width: sideWidth(unit: unit), action: delete)
                }
            }
            .frame(width: geometry.size.width)
        }
        .frame(height: keyHeight * 3 + rowGap * 2)
        .disabled(!enabled)
        .accessibilityLabel("Türkçe klavye")
    }

    private func sideWidth(unit: CGFloat) -> CGFloat {
        (unit * 3 + gap) / 2
    }

    private func letterRow(_ letters: [Character], unit: CGFloat) -> some View {
        HStack(spacing: gap) {
            ForEach(letters, id: \.self) { letter in
                if unavailable.contains(letter) {
                    Text(String(letter))
                        .font(.system(size: 22, weight: .regular, design: .rounded))
                        .frame(width: unit, height: keyHeight)
                        .foregroundStyle(Color.secondary.opacity(0.5))
                        .background(Palette.surface(scheme).opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityHidden(true)
                } else {
                    letterKey(letter, unit: unit)
                }
            }
        }
    }

    private func letterKey(_ letter: Character, unit: CGFloat) -> some View {
        Button { type(String(letter)) } label: {
            VStack(spacing: 1) {
                Text(String(letter))
                    .font(.system(size: 22, weight: states[letter] == nil ? .regular : .semibold, design: .rounded))
                if colourBlind, let state = states[letter] {
                    Image(systemName: state.symbol).font(.system(size: 6, weight: .heavy))
                }
            }
            .frame(width: unit, height: keyHeight)
            .foregroundStyle(cosmetics.tileInk(states[letter], scheme: scheme))
            .background(cosmetics.theme == "tiles.neon" && states[letter] != .invalid
                        ? Color(hex: 0x151A2D) : fill(for: letter), in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                if cosmetics.theme == "tiles.neon" {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(states[letter] == nil ? Palette.iris : fill(for: letter))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(GameKeyStyle())
        .accessibilityLabel(label(for: letter))
    }

    private func fill(for letter: Character) -> Color {
        cosmetics.tileFill(states[letter], scheme: scheme, accessible: colourBlind)
    }

    private func label(for letter: Character) -> String {
        let title = TurkishText.display(String(letter))
        return states[letter].map { "\(title), \($0.accessibilityName)" } ?? title
    }

    private func actionKey(_ symbol: String, label: String, width: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 20, weight: .semibold))
                .frame(width: width, height: keyHeight)
                .foregroundStyle(cosmetics.tileInk(nil, scheme: scheme))
                .background(cosmetics.tileFill(nil, scheme: scheme, accessible: colourBlind), in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(GameKeyStyle())
        .accessibilityLabel(label)
    }
}
