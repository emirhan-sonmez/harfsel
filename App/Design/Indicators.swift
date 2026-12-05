import SwiftUI
import Pow

@MainActor
struct ScoreCounter: View {
    let value: Int
    var large = false
    var animateOnAppear = false
    @State private var appeared = false
    @ScaledMetric(relativeTo: .largeTitle) private var largeSize: CGFloat = 64
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var displayed: Int { animateOnAppear && !appeared && !reduceMotion ? 0 : value }

    var body: some View {
        Text(displayed.trFormatted)
            .font(large ? .system(size: largeSize, weight: .heavy, design: .rounded) : .title2.bold())
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(displayed)))
            .animation(reduceMotion || scenePhase != .active ? nil : .snappy(duration: 0.35), value: displayed)
            .minimumScaleFactor(0.55)
            .lineLimit(1)
            .task { appeared = true }
    }
}

@MainActor
struct TimerRing: View {
    let remainingMs: Int
    let totalMs: Int

    private var seconds: Int { max(0, (remainingMs + 999) / 1000) }
    private var progress: Double { min(1, max(0, Double(remainingMs) / Double(max(1, totalMs)))) }

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.08), lineWidth: 5)
            Circle().trim(from: 0, to: progress)
                .stroke(seconds <= 10 ? Palette.saffron : Palette.iris,
                        style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(seconds)")
                .font(.title2.bold()).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
        }
        .frame(width: 62, height: 62)
        .modifier(GameChangeEffect(effect: .glow(color: Palette.saffron, radius: 5), value: seconds,
                                   enabled: (1...5).contains(seconds)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kalan süre")
        .accessibilityValue("\(seconds) saniye")
    }
}

@MainActor
struct StageProgress: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let score: Int
    let threshold: Int

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Etap puanı").foregroundStyle(Color.secondary)
                Spacer()
                Text("\(score) / \(threshold)").bold().monospacedDigit()
                    .contentTransition(.numericText(value: Double(score)))
                    .animation(reduceMotion || scenePhase != .active ? nil : .easeOut(duration: 0.35), value: score)
            }.font(.subheadline)
            ProgressView(value: Double(min(score, threshold)), total: Double(max(1, threshold)))
                .tint(Palette.iris)
                .accessibilityLabel("Etap hedefi")
                .accessibilityValue("\(score) puan, hedef \(threshold)")
        }
    }
}

@MainActor
struct Eyebrow: View {
    let text: String
    var body: some View {
        Text(text).font(.caption.weight(.bold)).tracking(2.5).foregroundStyle(Palette.iris)
    }
}
