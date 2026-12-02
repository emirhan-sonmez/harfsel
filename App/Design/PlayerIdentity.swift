import SwiftUI

@MainActor
struct PlayerName: View {
    let nickname: String
    var cosmetics: PublicCosmetics? = nil
    @Environment(\.colorScheme) private var scheme

    private var colors: [Color] {
        let dark = scheme == .dark
        let mint = Color(hex: dark ? 0x7DE3BE : 0x105C45)
        let saffron = Color(hex: dark ? 0xF5C265 : 0x744607)
        let iris = Color(hex: dark ? 0xD0C6FF : 0x5942B0)
        let rose = Color(hex: dark ? 0xFFC1D8 : 0x94224C)
        switch cosmetics?.name {
        case "name.mint": return [mint, mint]
        case "name.saffron": return [saffron, saffron]
        case "name.iris": return [iris, iris]
        case "name.rose": return [rose, rose]
        case "name.gradient": return [rose, iris, mint]
        default: return [.primary, .primary]
        }
    }

    var body: some View {
        Text(nickname)
            .foregroundStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
    }
}

@MainActor
struct PlayerAvatar: View {
    let nickname: String
    var cosmetics: PublicCosmetics? = nil
    var size: CGFloat = 36
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    private var frameID: String { cosmetics?.frame ?? "frame.none" }
    private var animated: Bool { ["frame.flame", "frame.crown", "frame.diamond"].contains(frameID) }
    private var colors: [Color] {
        switch frameID {
        case "frame.leaf": [Palette.mint, Color(hex: 0x7EA855)]
        case "frame.wave": [Color(hex: 0x599CEB), Palette.mint]
        case "frame.star", "frame.gold", "frame.crown": [Palette.saffron, Color(hex: 0xB98524)]
        case "frame.flame": [Color(hex: 0xEA6343), Palette.saffron]
        case "frame.silver": [Color(hex: 0x909EB1), Color(hex: 0xDCE3EF)]
        case "frame.diamond": [Color(hex: 0x71D8E9), Palette.iris, Color(hex: 0xD6B8F5)]
        default: [Palette.iris.opacity(0.25), Palette.iris.opacity(0.25)]
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !animated)) { context in
            let pulse = reduceMotion || !animated ? 0.5 : (sin(context.date.timeIntervalSinceReferenceDate * 2) + 1) / 2
            ZStack {
                Circle().fill(Palette.surface(scheme)).padding(size * 0.12)
                Text(String(nickname.prefix(1)).uppercased(with: Locale(identifier: "tr_TR")))
                    .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.primary)
                AvatarOutline(style: frameID)
                    .stroke(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                            style: StrokeStyle(lineWidth: max(1.5, size * 0.055), lineCap: .round,
                                               dash: frameID == "frame.silver" ? [size * 0.08, size * 0.04] : []))
                    .padding(size * 0.08)
                    .shadow(color: animated ? colors[0].opacity(0.3 + pulse * 0.4) : .clear,
                            radius: animated ? 1 + pulse * 3 : 0)
                if frameID == "frame.crown" || frameID == "frame.flame" {
                    Image(systemName: frameID == "frame.crown" ? "crown.fill" : "flame.fill")
                        .font(.system(size: size * 0.26, weight: .bold)).foregroundStyle(colors[0])
                        .offset(y: -size * 0.36)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct AvatarOutline: Shape {
    let style: String

    func path(in rect: CGRect) -> Path {
        switch style {
        case "frame.leaf":
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
            return path
        case "frame.star": return polygon(in: rect, points: 10, inner: 0.77)
        case "frame.diamond": return polygon(in: rect, points: 4, inner: 1)
        case "frame.gold": return polygon(in: rect, points: 6, inner: 1)
        case "frame.wave": return polygon(in: rect, points: 32, inner: 0.9)
        case "frame.flame": return polygon(in: rect, points: 16, inner: 0.82)
        case "frame.crown": return Path(roundedRect: rect, cornerRadius: rect.width * 0.22)
        case "frame.none": return Path()
        default: return Path(ellipseIn: rect)
        }
    }

    private func polygon(in rect: CGRect, points: Int, inner: CGFloat) -> Path {
        var path = Path()
        for index in 0..<points {
            let angle = Double(index) * 2 * .pi / Double(points) - .pi / 2
            let radius = min(rect.width, rect.height) / 2 * (index.isMultiple(of: 2) ? 1 : inner)
            let point = CGPoint(x: rect.midX + cos(angle) * radius, y: rect.midY + sin(angle) * radius)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}
