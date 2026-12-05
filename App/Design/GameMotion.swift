import SwiftUI
import Pow

@MainActor
struct GameChangeEffect<Value: Equatable>: ViewModifier {
    let effect: AnyChangeEffect
    let value: Value
    var enabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        if reduceMotion || scenePhase != .active {
            content
        } else {
            content.changeEffect(effect, value: value, isEnabled: enabled)
        }
    }
}

@MainActor
struct GameKeyStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    func makeBody(configuration: Configuration) -> some View {
        if reduceMotion || scenePhase != .active {
            configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
        } else {
            configuration.label.conditionalEffect(.pushDown, condition: configuration.isPressed)
        }
    }
}

@MainActor
struct MilestoneSymbol: View {
    let symbol: String
    var color: Color = Palette.iris
    var size: CGFloat = 76
    var enabled = true
    @State private var appeared = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .light)).foregroundStyle(color)
            .modifier(GameChangeEffect(effect: .shine(duration: 0.7), value: appeared, enabled: enabled))
            .modifier(GameChangeEffect(effect: .glow(color: color, radius: 8), value: appeared, enabled: enabled))
            .onAppear { appeared = true }
    }
}

@MainActor
struct LeagueRewardBanner: View {
    let text: String
    @State private var appeared = false
    @State private var sound: SoundPlayer?
    @Environment(\.cosmetics) private var cosmetics
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("haptics") private var haptics = true

    var body: some View {
        Label(text, systemImage: "gift.fill")
            .font(.subheadline.bold()).padding(16)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            .modifier(GameChangeEffect(effect: .shine(duration: 0.7), value: appeared))
            .padding().allowsHitTesting(false)
            .accessibilityAddTraits(.updatesFrequently)
            .sensoryFeedback(.success, trigger: appeared) { _, _ in haptics }
            .onAppear {
                guard scenePhase == .active else { return }
                appeared = true
                let player = SoundPlayer()
                player.cosmetics = cosmetics
                sound = player
                player.play(.stagePass)
            }
            .onChange(of: scenePhase) { _, phase in if phase != .active { sound?.stop() } }
            .onDisappear { sound?.stop() }
    }
}


@MainActor
struct TileMotion: ViewModifier {
    let enabled: Bool
    let solved: Bool
    let typedLetter: Character?

    func body(content: Content) -> some View {
        if enabled {
            content
                .keyframeAnimator(initialValue: CGFloat.zero, trigger: solved) { content, lift in
                    content.offset(y: solved ? lift : 0)
                } keyframes: { _ in
                    LinearKeyframe(-3, duration: 0.08)
                    LinearKeyframe(0, duration: 0.08)
                }
                .keyframeAnimator(initialValue: CGFloat(1), trigger: typedLetter) { content, scale in
                    content.scaleEffect(typedLetter == nil ? 1 : scale)
                } keyframes: { _ in
                    LinearKeyframe(1.06, duration: 0.07)
                    LinearKeyframe(1, duration: 0.13)
                }
        } else {
            content
        }
    }
}
