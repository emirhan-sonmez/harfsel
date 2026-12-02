import SwiftUI
import HarfselKit

@MainActor
enum Palette {
    static let iris = Color(hex: 0x7C6CF2)
    static let mint = Color(hex: 0x2BC4A0)
    static let saffron = Color(hex: 0xF2A93B)
    static let ink = Color(hex: 0x0F1220)

    static func invalid(_ scheme: ColorScheme) -> Color {
        Color(hex: scheme == .dark ? 0xE5484D : 0xD93A3F)
    }

    static func background(_ scheme: ColorScheme) -> Color {
        Color(hex: scheme == .dark ? 0x0F1220 : 0xF6F4EE)
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        Color(hex: scheme == .dark ? 0x1A1F33 : 0xFFFFFF)
    }

    static func letter(_ state: LetterState, scheme: ColorScheme, accessible: Bool) -> Color {
        switch state {
        case .correct: return accessible ? Color(hex: 0x3D7BF7) : mint
        case .present: return accessible ? Color(hex: 0xF28C28) : saffron
        case .absent: return Color(hex: scheme == .dark ? 0x3A4157 : 0xC9CCD6)
        case .invalid: return invalid(scheme)
        }
    }

    static func letterInk(_ state: LetterState?, scheme: ColorScheme) -> Color {
        state == .invalid || (state == .absent && scheme == .dark) ? Color.white : ink
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255, opacity: 1)
    }
}

@MainActor
struct AppBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Palette.background(scheme)
            RadialGradient(colors: [Palette.iris.opacity(0.14), Color.clear],
                           center: .topTrailing, startRadius: 0, endRadius: 550)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

@MainActor
struct Surface<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content.padding(20)
            .background(Palette.surface(scheme), in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.primary.opacity(0.05)))
    }
}

@MainActor
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(Color.white)
            .background(Palette.iris, in: RoundedRectangle(cornerRadius: 18))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
    }
}
