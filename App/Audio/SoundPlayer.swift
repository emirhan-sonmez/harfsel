import AVFoundation

@MainActor
final class SoundPlayer {
    enum Cue: CaseIterable {
        case tick, key, correct, present, wrong, stagePass, fail, bank, superWin

        var notes: [Double] {
            switch self {
            case .tick: return [900]
            case .key: return [420]
            case .correct: return [523, 659, 784]
            case .present: return [440, 554]
            case .wrong: return [220, 196]
            case .stagePass: return [523, 659, 784, 1047]
            case .fail: return [330, 262, 196]
            case .bank: return [659, 784, 1047]
            case .superWin: return [523, 659, 784, 1047, 1319]
            }
        }

        var noteDuration: Double {
            switch self {
            case .key: return 0.035
            case .tick: return 0.025
            default: return 0.085
            }
        }
    }

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format: AVAudioFormat?
    var cosmetics = Cosmetics()
    private var buffers: [String: [Cue: AVAudioPCMBuffer]] = [:]
    private var connected = false
    private var sessionActive = false

    init() {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)
        self.format = format
    }

    func play(_ cue: Cue) {
        guard UserDefaults.standard.object(forKey: "sound") as? Bool ?? true else { return }
        guard let format else { return }
        let pack = cosmetics.sound
        if buffers[pack] == nil {
            var built: [Cue: AVAudioPCMBuffer] = [:]
            for value in Cue.allCases { built[value] = Self.makeBuffer(for: value, pack: pack, format: format) }
            buffers[pack] = built
        }
        guard let buffer = buffers[pack]?[cue] else { return }
        do {
            if !sessionActive {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
                try session.setActive(true)
                sessionActive = true
            }
            if !connected {
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: format)
                connected = true
            }
            if !engine.isRunning { try engine.start() }
            player.stop()
            player.scheduleBuffer(buffer)
            player.play()
        } catch {
            engine.stop()
            sessionActive = false
        }
    }

    func stop() {
        player.stop()
        engine.stop()
        if sessionActive {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            sessionActive = false
        }
    }

    private static func makeBuffer(for cue: Cue, pack: String, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let samplesPerNote = Int(44100 * cue.noteDuration)
        let count = samplesPerNote * cue.notes.count
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
              let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(count)
        for (note, frequency) in cue.notes.enumerated() {
            for frame in 0..<samplesPerNote {
                let time = Double(frame) / 44100
                let progress = Double(frame) / Double(samplesPerNote)
                let envelope = min(1, progress * 12) * pow(1 - progress, 2)
                let phase = 2 * Double.pi * frequency * time
                let wave: Double
                switch pack {
                case "sound.typewriter":
                    let noise = sin(Double(frame * 127 + note * 71) * 12.9898) * 43758.5453
                    let click = (noise - floor(noise)) * 2 - 1
                    wave = (click * 0.8 + sin(phase * 2) * 0.3) * exp(-time * 150)
                case "sound.chiptune":
                    wave = sin(phase) >= 0 ? 0.65 : -0.65
                case "sound.piano":
                    wave = (sin(phase) + 0.35 * sin(phase * 2) + 0.16 * sin(phase * 3)) * exp(-time * 12)
                case "sound.marimba":
                    wave = (sin(phase) + 0.4 * sin(phase * 4) * exp(-time * 75)) * exp(-time * 24)
                default:
                    wave = sin(phase) + 0.16 * sin(phase * 2)
                }
                samples[note * samplesPerNote + frame] = Float(wave * envelope * 0.16)
            }
        }
        return buffer
    }
}
