import SwiftUI

@MainActor
struct CosmeticBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.cosmetics) private var cosmetics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion || cosmetics.background != "bg.aurora")) { context in
            let colors = cosmetics.backgroundColors(scheme)
            let phase = reduceMotion ? 0 : sin(context.date.timeIntervalSinceReferenceDate / 8)
            ZStack {
                colors[0]
                RadialGradient(colors: [colors[1].opacity(cosmetics.background == "bg.night" ? 1 : 0.55), .clear],
                               center: cosmetics.background == "bg.aurora"
                                ? UnitPoint(x: 0.5 + phase * 0.35, y: 0.2) : .topTrailing,
                               startRadius: 0, endRadius: 550)
                if cosmetics.background == "bg.aurora" {
                    LinearGradient(colors: [.clear, Palette.iris.opacity(0.12), .clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
