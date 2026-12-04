import SwiftUI
import HarfselKit

struct Cosmetics: Equatable, Sendable {
    var equipped = MarketCatalog.defaults
    var theme: String { equipped["tiles"] ?? "tiles.classic" }
    var background: String { equipped["bg"] ?? "bg.night" }
    var sound: String { equipped["sound"] ?? "sound.classic" }
    var celebration: String { equipped["celebration"] ?? "celebration.classic" }
    var share: String { equipped["share"] ?? "share.classic" }
    var publicStyle: PublicCosmetics { PublicCosmetics(frame: equipped["frame"], name: equipped["name"]) }

    func preview(_ item: MarketItem) -> Cosmetics {
        var result = self
        result.equipped[item.kind.rawValue] = item.id
        return result
    }
}

private struct CosmeticsKey: EnvironmentKey {
    static let defaultValue = Cosmetics()
}

extension EnvironmentValues {
    var cosmetics: Cosmetics {
        get { self[CosmeticsKey.self] }
        set { self[CosmeticsKey.self] = newValue }
    }
}

@MainActor
extension Cosmetics {
    func tileFill(_ state: LetterState?, scheme: ColorScheme, accessible: Bool) -> Color {
        if let state {
            if accessible, state == .correct || state == .present {
                return Color(hex: state == .correct ? 0x7EA9FF : 0xFFAD59)
            }
            if state == .invalid { return Color(hex: 0xB92332) }
            if state == .absent { return Color(hex: scheme == .dark ? 0x3A4157 : 0xC9CCD6) }
            switch theme {
            case "tiles.paper": return Color(hex: state == .correct ? 0xA8C6A0 : 0xE2C58A)
            case "tiles.pastel": return Color(hex: state == .correct ? 0xAFE1CD : 0xF5D6A0)
            case "tiles.wood": return Color(hex: state == .correct ? 0xAAC591 : 0xE7BB76)
            case "tiles.marble": return Color(hex: state == .correct ? 0xD5BD74 : 0xC5B6E9)
            default: return Palette.letter(state, scheme: scheme, accessible: false)
            }
        }
        switch theme {
        case "tiles.paper": return Color(hex: 0xF2E6CF)
        case "tiles.pastel": return Color(hex: scheme == .dark ? 0x343448 : 0xEFE9FA)
        case "tiles.wood": return Color(hex: 0xD9B383)
        case "tiles.marble": return Color(hex: 0xE6E7EB)
        case "tiles.neon": return Color(hex: 0x151A2D)
        default: return Palette.surface(scheme)
        }
    }

    func tileInk(_ state: LetterState?, scheme: ColorScheme) -> Color {
        if theme == "tiles.neon" || state == .invalid || (state == .absent && scheme == .dark) { return .white }
        if state != nil { return Palette.ink }
        switch theme {
        case "tiles.paper", "tiles.wood", "tiles.marble": return Palette.ink
        case "tiles.neon": return .white
        default: return .primary
        }
    }

    func backgroundColors(_ scheme: ColorScheme) -> [Color] {
        let dark = scheme == .dark
        switch background {
        case "bg.sand": return [Color(hex: dark ? 0x231D19 : 0xFAEED8), Color(hex: dark ? 0x554029 : 0xE9CB92)]
        case "bg.forest": return [Color(hex: dark ? 0x101F1B : 0xEAF3E7), Color(hex: dark ? 0x214C3D : 0xB5D9C0)]
        case "bg.dawn": return [Color(hex: dark ? 0x251A2C : 0xFFF0E8), Color(hex: dark ? 0x663B51 : 0xF4C9CE)]
        case "bg.aurora": return [Color(hex: dark ? 0x101D2D : 0xEDF5FA), Color(hex: dark ? 0x245C59 : 0xB9DED8)]
        default: return [Palette.background(scheme), Palette.iris.opacity(0.14)]
        }
    }
}
