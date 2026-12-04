import SwiftUI

@MainActor
struct CelebrationEffect: View {
    let trigger: Int
    var large = false
    @Environment(\.cosmetics) private var cosmetics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var began: Date?

    var body: some View {
        Group {
            if let began {
                if reduceMotion || cosmetics.celebration == "celebration.classic" {
                    Image(systemName: "sparkles")
                        .font(large ? .largeTitle : .title2)
                        .foregroundStyle(Palette.mint)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(.top, 12)
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                        Canvas { context, size in
                            let elapsed = timeline.date.timeIntervalSince(began)
                            let progress = min(1, max(0, elapsed / 1.6))
                            let count = large ? 64 : 24
                            for index in 0..<count {
                                drawParticle(index, progress: progress, size: size, context: &context)
                            }
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: trigger) {
            guard trigger > 0 else { return }
            began = .now
            do { try await Task.sleep(for: .milliseconds(reduceMotion ? 600 : 1700)) }
            catch { return }
            began = nil
        }
    }

    private func drawParticle(_ index: Int, progress: Double, size: CGSize, context: inout GraphicsContext) {
        let fraction = Double((index * 37) % 101) / 100
        let width = min(size.width, large ? 700 : 240)
        let height = min(size.height, large ? 420 : 130)
        let baseX = (size.width - width) / 2
        let stars = cosmetics.celebration == "celebration.stars"
        let fireworks = cosmetics.celebration == "celebration.fireworks"
        let angle = Double(index) * 2.39996
        let x = fireworks ? size.width / 2 + cos(angle) * width * 0.45 * progress : baseX + width * fraction
        let y = fireworks
            ? height * 0.45 + sin(angle) * height * 0.4 * progress + progress * progress * 35
            : -12 + height * progress * (0.7 + Double(index % 5) * 0.09)
        let color = [Palette.mint, Palette.saffron, Palette.iris, Color(hex: 0xF18DA9)][index % 4]
        var local = context
        local.opacity = max(0, 1 - progress)
        local.translateBy(x: x, y: y)
        local.rotate(by: .degrees(progress * Double(index % 7) * 90))
        let rect = CGRect(x: -4, y: -4, width: 8, height: stars ? 8 : 5)
        let path = stars ? AvatarOutline(style: "frame.star").path(in: rect)
            : fireworks ? Path(ellipseIn: rect) : Path(rect)
        local.fill(path, with: .color(color))
    }
}
