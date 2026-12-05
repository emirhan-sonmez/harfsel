import Foundation

enum MarketKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case tiles, frame, name, bg, sound, celebration, reaction, share
    var id: String { rawValue }
    var title: String {
        switch self {
        case .tiles: "Karolar"
        case .frame: "Çerçeveler"
        case .name: "İsim rengi"
        case .bg: "Arka plan"
        case .sound: "Sesler"
        case .celebration: "Kutlamalar"
        case .reaction: "Tepkiler"
        case .share: "Paylaşım kartı"
        }
    }
}

struct MarketItem: Codable, Sendable, Identifiable, Equatable {
    let id: String
    let kind: MarketKind
    let price: Int?
    var league: String? = nil
    var owned: Bool
    var equipped: Bool
    var title: String { MarketCatalog.names[id] ?? id }
    var leagueTarget: Int? {
        switch id {
        case "frame.silver": 300
        case "frame.gold": 800
        case "frame.diamond": 1500
        default: nil
        }
    }
}

struct MarketResponse: Codable, Sendable {
    var coins: Int
    var items: [MarketItem]
}

struct PublicCosmetics: Codable, Sendable, Equatable {
    var frame: String? = nil
    var name: String? = nil
}

enum MarketCatalog {
    static let names: [String: String] = [
        "tiles.classic": "Klasik", "tiles.paper": "Kâğıt", "tiles.pastel": "Pastel",
        "tiles.wood": "Ahşap", "tiles.marble": "Mermer", "tiles.neon": "Neon",
        "frame.none": "Çerçevesiz", "frame.leaf": "Yaprak", "frame.wave": "Dalga",
        "frame.star": "Yıldız", "frame.flame": "Alev", "frame.crown": "Taç",
        "frame.silver": "Gümüş Lig", "frame.gold": "Altın Lig", "frame.diamond": "Elmas Lig",
        "name.default": "Varsayılan", "name.mint": "Nane", "name.saffron": "Safran",
        "name.iris": "Süsen", "name.rose": "Gül", "name.gradient": "Gökkuşağı",
        "bg.night": "Gece", "bg.sand": "Kum", "bg.forest": "Orman", "bg.dawn": "Şafak",
        "bg.aurora": "Kutup Işığı", "sound.classic": "Klasik", "sound.typewriter": "Daktilo",
        "sound.chiptune": "8-bit", "sound.piano": "Piyano", "sound.marimba": "Marimba",
        "celebration.classic": "Klasik", "celebration.confetti": "Konfeti",
        "celebration.stars": "Yıldız Yağmuru", "celebration.fireworks": "Havai Fişek",
        "celebration.letters": "Harf yağmuru", "celebration.aurora": "Kutup ışığı",
        "celebration.firework_gold": "Altın havai fişek",
        "reaction.basic": "Temel tepkiler", "reaction.fun": "Eğlenceli tepkiler",
        "share.classic": "Klasik kart", "share.tiles": "Karo kart", "share.minimal": "Sade kart"
    ]
    static let defaults: [String: String] = [
        "tiles": "tiles.classic", "frame": "frame.none", "name": "name.default",
        "bg": "bg.night", "sound": "sound.classic", "celebration": "celebration.classic",
        "share": "share.classic"
    ]
    static let reactions = [
        "reaction.basic": ["Helal!", "👏", "Az kaldı!", "😮"],
        "reaction.fun": ["🔥", "Rövanş!", "😅", "Bravo!"]
    ]
    static let items: [MarketItem] = {
        let groups: [(MarketKind, [(String, Int)])] = [
            (.tiles, [("classic", 0), ("paper", 500), ("pastel", 500), ("wood", 600), ("marble", 700), ("neon", 800)]),
            (.frame, [("none", 0), ("leaf", 300), ("wave", 400), ("star", 600), ("flame", 1200),
                      ("crown", 2000), ("silver", 0), ("gold", 0), ("diamond", 0)]),
            (.name, [("default", 0), ("mint", 150), ("saffron", 150), ("iris", 200), ("rose", 200), ("gradient", 1000)]),
            (.bg, [("night", 0), ("sand", 400), ("forest", 400), ("dawn", 400), ("aurora", 900)]),
            (.sound, [("classic", 0), ("typewriter", 500), ("chiptune", 500), ("piano", 600), ("marimba", 600)]),
            (.celebration, [("classic", 0), ("confetti", 300), ("stars", 500), ("fireworks", 700),
                            ("letters", 900), ("aurora", 1200), ("firework_gold", 1600)]),
            (.reaction, [("basic", 0), ("fun", 300)]),
            (.share, [("classic", 0), ("tiles", 300), ("minimal", 300)])
        ]
        let leagues = ["silver": "Gümüş", "gold": "Altın", "diamond": "Elmas"]
        return groups.flatMap { kind, entries in
            entries.map { suffix, price in
                let id = "\(kind.rawValue).\(suffix)"
                let league = kind == .frame ? leagues[suffix] : nil
                return MarketItem(id: id, kind: kind, price: price, league: league,
                                  owned: price == 0 && league == nil, equipped: defaults[kind.rawValue] == id)
            }
        }
    }()
}
