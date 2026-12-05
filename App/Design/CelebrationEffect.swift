import SwiftUI
import Vortex

@MainActor
struct CelebrationEffect: View {
    let trigger: Int
    var large = false
    var duration: Double = 1.2
    var enabled = true
    var scope = ""
    @Environment(\.cosmetics) private var cosmetics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var system: VortexSystem?
    @State private var showing = false
    @State private var playedTrigger: Int?

    private var playback: String {
        "\(trigger)-\(scope)-\(enabled)-\(scenePhase == .active)-\(reduceMotion)-\(cosmetics.celebration)"
    }

    var body: some View {
        Group {
            if showing && enabled && scenePhase == .active {
                if reduceMotion {
                    Image(systemName: "sparkles")
                        .font(large ? .largeTitle : .title2)
                        .foregroundStyle(Palette.mint)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(.top, 12)
                } else if let system {
                    VortexView(system, targetFrameRate: 30) {
                        Image(systemName: "sparkle").font(.system(size: 10)).foregroundStyle(.white).tag("sparkle")
                        Image(systemName: "star.fill").font(.system(size: 12)).foregroundStyle(.white).tag("star")
                        RoundedRectangle(cornerRadius: 2).fill(.white).frame(width: 6, height: 10).tag("confetti")
                        Circle().fill(.white).frame(width: 5, height: 5).tag("spark")
                        Circle().fill(RadialGradient(colors: [.white.opacity(0.65), .white.opacity(0)],
                                                    center: .center, startRadius: 0, endRadius: 22))
                            .frame(width: 44, height: 44).tag("glow")
                        ForEach(Array("HARFÇĞİÖŞÜ"), id: \.self) { letter in
                            Text(String(letter)).font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(Palette.ink).frame(width: 21, height: 23)
                                .background(.white, in: RoundedRectangle(cornerRadius: 5))
                                .tag(String(letter))
                        }
                    }
                    .id(system.id)
                }
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: playback) {
            showing = false
            system = nil
            guard trigger > 0, trigger != playedTrigger, enabled, scenePhase == .active else { return }
            playedTrigger = trigger
            let lifetime = min(1.2, max(0.3, duration))
            if !reduceMotion {
                system = CelebrationParticles.make(cosmetics.celebration, large: large, duration: lifetime)
            }
            showing = true
            do { try await Task.sleep(for: .seconds(reduceMotion ? min(0.6, lifetime) : lifetime)) }
            catch { return }
            showing = false
            system = nil
        }
        .onDisappear { showing = false; system = nil }
    }
}

@MainActor
private enum CelebrationParticles {
    static func make(_ id: String, large: Bool, duration: Double) -> VortexSystem {
        let mint: VortexSystem.Color = [43.0 / 255, 196.0 / 255, 160.0 / 255]
        let iris: VortexSystem.Color = [124.0 / 255, 108.0 / 255, 242.0 / 255]
        let gold: VortexSystem.Color = [242.0 / 255, 169.0 / 255, 59.0 / 255]
        let ramps: [[VortexSystem.Color]] = [mint, iris, gold].map { [$0, $0, .clear] }
        let system = VortexSystem(tags: ["sparkle"], position: [0.5, 0.2],
                                  shape: .box(width: 0.65, height: 0.15), birthRate: 60 / duration,
                                  emissionLimit: large ? 14 : 8, emissionDuration: duration,
                                  idleDuration: 10, lifespan: duration * 0.65, speed: 0.12 / duration,
                                  angleRange: .degrees(90), colors: .ramp(mint, mint, .clear),
                                  size: large ? 1 : 0.8, sizeMultiplierAtDeath: 0.5)
        switch id {
        case "celebration.confetti", "celebration.stars", "celebration.letters":
            let letters = id == "celebration.letters"
            system.tags = letters ? Array("HARFÇĞİÖŞÜ").map(String.init)
                : [id == "celebration.stars" ? "star" : "confetti"]
            system.position = [0.5, 0.04]
            system.shape = .box(width: 0.85, height: 0.06)
            system.emissionLimit = letters ? (large ? 24 : 12) : (large ? 48 : 24)
            system.birthRate = Double(system.emissionLimit ?? 24) / (duration * 0.2)
            system.lifespan = duration * 0.75
            system.speed = 0.5 / duration
            system.speedVariation = 0.1 / duration
            system.angle = .degrees(180)
            system.angleRange = .degrees(30)
            system.acceleration = [0, 0.3 / (duration * duration)]
            system.angularSpeed = [0, 0, letters ? 0.5 : 1.2]
            system.angularSpeedVariation = [0, 0, 0.5]
            system.colors = .randomRamp(ramps)
            system.sizeMultiplierAtDeath = 0.85
        case "celebration.aurora":
            system.tags = ["glow"]
            system.position = [0.5, 0.35]
            system.shape = .box(width: 0.75, height: 0.25)
            system.emissionLimit = large ? 20 : 10
            system.birthRate = Double(system.emissionLimit ?? 10) / (duration * 0.25)
            system.colors = .randomRamp([.clear, mint, .clear], [.clear, iris, .clear])
            system.speed = 0.16 / duration
            system.size = large ? 1.5 : 1
            system.sizeMultiplierAtDeath = 1.5
        case "celebration.fireworks", "celebration.firework_gold":
            let golden = id == "celebration.firework_gold"
            let explosion = VortexSystem(tags: [golden ? "sparkle" : "spark"], spawnOccasion: .onDeath,
                                         birthRate: 240 / duration, emissionLimit: large ? 28 : 18,
                                         lifespan: duration * 0.5, speed: 0.5 / duration,
                                         speedVariation: 0.12 / duration, angleRange: .degrees(360),
                                         acceleration: [0, 0.2 / (duration * duration)],
                                         colors: golden ? .ramp(gold, gold, .clear) : .randomRamp(ramps),
                                         size: 0.8, sizeMultiplierAtDeath: 0.2)
            system.tags = ["spark"]
            system.secondarySystems = [explosion]
            system.position = [0.5, 0.5]
            system.shape = .box(width: large ? 0.35 : 0.1, height: 0)
            system.emissionLimit = large ? 2 : 1
            system.birthRate = 30 / duration
            system.lifespan = duration * 0.22
            system.speed = 0.8 / duration
            system.angleRange = .degrees(20)
            system.colors = .ramp(golden ? gold : mint, .clear)
        default: break
        }
        return system
    }
}
