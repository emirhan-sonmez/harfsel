import SwiftUI
import HarfselKit

@MainActor
struct LetterTile: View {
    let letter: Character?
    var state: LetterState? = nil
    var isHint = false
    var selected = false
    var index = 0
    var animated = true
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("colourBlind") private var colourBlind = false
    @State private var revealed = false
    @State private var angle = 0.0

    private var visibleState: LetterState? { revealed || !animated ? state : nil }
    private var fill: Color {
        if let visibleState {
            return Palette.letter(visibleState, scheme: scheme, accessible: colourBlind)
        }
        return Palette.surface(scheme)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: min(14, geometry.size.width * 0.2)).fill(fill)
                Text(letter.map { TurkishText.display(String($0)) } ?? "")
                    .font(.system(size: min(36, geometry.size.width * 0.48), weight: .heavy, design: .rounded))
                    .foregroundStyle(visibleState == nil ? Color.primary : Palette.letterInk(visibleState, scheme: scheme))
                    .opacity(isHint && visibleState == nil ? 0.5 : 1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if colourBlind, let visibleState {
                    Image(systemName: visibleState.symbol)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Palette.letterInk(visibleState, scheme: scheme))
                        .padding(5)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: min(14, geometry.size.width * 0.2))
                    .strokeBorder(selected ? Palette.iris : Color.primary.opacity(0.12), lineWidth: selected ? 2 : 1)
            }
            .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .task(id: state) {
            guard state != nil else { revealed = false; angle = 0; return }
            guard animated && !reduceMotion else { revealed = true; return }
            do {
                try await Task.sleep(for: .milliseconds(index * 85))
                withAnimation(.easeIn(duration: 0.12)) { angle = 90 }
                try await Task.sleep(for: .milliseconds(120))
                revealed = true
                angle = -90
                withAnimation(.easeOut(duration: 0.16)) { angle = 0 }
            } catch {
                revealed = true
                angle = 0
            }
        }
    }

    private var accessibilityText: String {
        let value = letter.map { TurkishText.display(String($0)) } ?? "Boş"
        if let state { return "\(value), \(state.accessibilityName)" }
        return isHint ? "\(value), doğru yerde, ipucu" : value
    }
}
