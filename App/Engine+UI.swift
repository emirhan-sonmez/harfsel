import HarfselKit

extension LetterState {
    var accessibilityName: String {
        switch self {
        case .correct: return "doğru yerde"
        case .present: return "kelimede var, başka yerde"
        case .absent: return "kelimede yok"
        case .invalid: return "sözlükte yok, hak kullanıldı"
        }
    }

    var symbol: String {
        switch self {
        case .correct: return "checkmark"
        case .present: return "circle.fill"
        case .absent: return "minus"
        case .invalid: return "xmark"
        }
    }
}

extension RunState {
    var isFinished: Bool {
        if case .finished = phase { return true }
        return false
    }

    var isFinal: Bool {
        switch phase {
        case .finalLadder, .finalChoice, .superOffer, .superWord: return true
        default: return false
        }
    }

    var stageNumber: Int? {
        switch phase {
        case .stage(let index), .lock(let index), .stageResult(let index, _): return index
        case .stage3: return 3
        default: return nil
        }
    }

    var title: String {
        switch phase {
        case .stage(1): return "İlk adım"
        case .stage: return "Bir harf daha"
        case .lock: return "Kilit kelime"
        case .stage3: return "Zamana karşı"
        case .finalLadder, .finalChoice: return "Final merdiveni"
        case .superOffer, .superWord: return "Süper kelime"
        case .stageResult: return "Etap tamamlandı"
        case .finished: return "Oyun sonucu"
        }
    }
}

extension WordBank {
    var supportsStandardRun: Bool {
        (4...7).allSatisfy { !answers(length: $0).isEmpty }
            && !lockWords(lengths: GameConfig.standard.lock1Lengths).isEmpty
            && !lockWords(lengths: GameConfig.standard.lock2Lengths).isEmpty
    }
}
