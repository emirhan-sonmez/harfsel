import AVFoundation

@MainActor
final class SoundPlayer {
    enum Cue {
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
    private var connected = false

    func play(_ cue: Cue) {
        guard UserDefaults.standard.object(forKey: "sound") as? Bool ?? true else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            guard let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1) else { return }
            if !connected {
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: format)
                connected = true
            }
            if !engine.isRunning { try engine.start() }
            let samplesPerNote = Int(44100 * cue.noteDuration)
            let count = samplesPerNote * cue.notes.count
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
                  let samples = buffer.floatChannelData?[0] else { return }
            buffer.frameLength = AVAudioFrameCount(count)
            for (note, frequency) in cue.notes.enumerated() {
                for frame in 0..<samplesPerNote {
                    let time = Double(frame) / 44100
                    let progress = Double(frame) / Double(samplesPerNote)
                    let envelope = min(1, progress * 12) * pow(1 - progress, 2)
                    let wave = sin(2 * .pi * frequency * time) + 0.16 * sin(4 * .pi * frequency * time)
                    samples[note * samplesPerNote + frame] = Float(wave * envelope * 0.16)
                }
            }
            player.stop()
            player.scheduleBuffer(buffer)
            player.play()
        } catch {
            engine.stop()
        }
    }

    func stop() {
        player.stop()
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
