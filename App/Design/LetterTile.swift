import SwiftUI
import Pow
import HarfselKit

@MainActor
struct LetterTile: View {
    let letter: Character?
    var state: LetterState? = nil
    var isHint = false
    var selected = false
    var index = 0
    var animated = true
    var solved = false
    var revealLetter: Character? = nil
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.cosmetics) private var cosmetics
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("colourBlind") private var colourBlind = false
    @State private var revealed = false
    @State private var angle = 0.0

    private var motionEnabled: Bool { animated && !reduceMotion && scenePhase == .active }

    private var visibleState: LetterState? { revealed || !animated ? state : nil }
    private var fill: Color {
        cosmetics.tileFill(visibleState, scheme: scheme, accessible: colourBlind)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: min(14, geometry.size.width * 0.2))
                    .fill(cosmetics.theme == "tiles.neon" && visibleState != .invalid ? Color(hex: 0x151A2D) : fill)
                if visibleState != .invalid && visibleState != .absent {
                    TileTexture(theme: cosmetics.theme)
                        .clipShape(RoundedRectangle(cornerRadius: min(14, geometry.size.width * 0.2)))
                }
                Text(letter.map { TurkishText.display(String($0)) } ?? "")
                    .font(.system(size: min(36, geometry.size.width * 0.48), weight: .heavy, design: .rounded))
                    .foregroundStyle(cosmetics.tileInk(visibleState, scheme: scheme))
                    .shadow(color: cosmetics.theme == "tiles.wood" ? .white.opacity(0.35) : .clear, radius: 0, x: 0, y: 1)
                    .opacity(isHint && visibleState == nil ? 0.82 : 1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if colourBlind, let visibleState {
                    Image(systemName: visibleState.symbol)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(cosmetics.tileInk(visibleState, scheme: scheme))
                        .padding(5)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: min(14, geometry.size.width * 0.2))
                    .strokeBorder(selected ? Palette.iris : cosmetics.theme == "tiles.neon" ? (visibleState == nil ? Palette.iris : fill) : Color.primary.opacity(0.12), lineWidth: selected ? 2 : 1)
            }
            .shadow(color: cosmetics.theme == "tiles.neon" ? (visibleState == nil ? Palette.iris : fill).opacity(0.4) : .clear, radius: 4)
            .rotation3DEffect(.degrees(motionEnabled ? angle : 0), axis: (x: 1, y: 0, z: 0))
            .modifier(GameChangeEffect(effect: .glow(color: Palette.mint, radius: 6), value: revealLetter,
                                       enabled: animated && revealLetter != nil))
            .modifier(TileMotion(enabled: motionEnabled, solved: solved && revealed,
                                 typedLetter: state == nil && !isHint ? letter : nil))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .onChange(of: motionEnabled) { _, enabled in
            if !enabled { revealed = state != nil; angle = 0 }
        }
        .task(id: state) {
            guard state != nil else { revealed = false; angle = 0; return }
            guard motionEnabled else { revealed = true; angle = 0; return }
            do {
                try await Task.sleep(for: .milliseconds(index * 85))
                guard motionEnabled else { revealed = true; angle = 0; return }
                withAnimation(.easeIn(duration: 0.12)) { angle = 90 }
                try await Task.sleep(for: .milliseconds(120))
                guard motionEnabled else { revealed = true; angle = 0; return }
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
