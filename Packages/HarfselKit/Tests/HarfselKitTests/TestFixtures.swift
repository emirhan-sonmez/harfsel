import HarfselKit

enum TestFixtures {
    static func makeBank() -> WordBank {
        let answers4 = [
            "ağaç", "anne", "baba", "çatı", "dağa",
            "elma", "gemi", "hava", "ışık", "iğne",
            "kale", "kedi", "masa", "mavi", "okul",
            "öykü", "para", "saat", "şaka", "taze",
            "uçak", "üzüm", "yazı", "yurt"
        ]
        let extraValid4 = ["kasa", "kura", "kara", "kısa", "mert", "sarı", "tuzl", "arpa"]
        let answers5 = [
            "anane", "bahçe", "çanta", "deniz", "ekmek",
            "fırın", "güneş", "haber", "ırmak", "insan",
            "kalem", "kitap", "limon", "masal", "nehir",
            "orman", "ördek", "pazar", "sabah", "şehir",
            "tabak", "uçurt", "üzgün", "yağmur".prefix(5).description
        ]
        let cleanAnswers5 = answers5.filter { $0.count == 5 } + ["yıldz".replacingOccurrences(of: "dz", with: "ız")]
        let valid5 = Array(Set(cleanAnswers5 + ["kekek", "kader", "bilet", "aaaaa", "naaan", "kaban", "kapak", "kavak"])).sorted()
        let answers6 = [
            "arkada", "bardak", "çileki", "defter", "ekranı",
            "fındık", "gözlük", "hayvan", "ıspana", "insanı",
            "kalemi", "köprüd", "makine", "pencre"
        ].filter { $0.count == 6 }
        let answers7 = [
            "arkadaş", "bilgili", "çalışma", "düşünce", "eğlence",
            "gelecek", "hazırlk".replacingOccurrences(of: "lk", with: "ık"),
            "istanbul", "kitaplık", "merhaba", "öğrenci", "pencere"
        ].filter { $0.count == 7 }
        let lock9 = [
            "açıklamaı", "arkadaşça", "başlangıç", "bilimadam",
            "çalışkanl", "gökyüzünd", "karadeniz", "kütüphane"
        ].filter { $0.count == 9 }
        let lock10 = [
            "bilgisayar", "cumhuriyet", "değerlendi", "güneşlenme",
            "kahramanlk".replacingOccurrences(of: "lk", with: "ık"),
            "matematikç", "öğretmenlk".replacingOccurrences(of: "lk", with: "ik"),
            "üniversite"
        ].filter { $0.count == 10 }
        let lock11 = [
            "bilgisayarc", "çalışkanlık", "değişiklikl", "haberleşmek",
            "kütüphaneci", "öğretmenlik", "sorumlulukl", "teknolojisi"
        ].filter { $0.count == 11 }

        return WordBank(lists: [
            .answer(4): answers4.sorted(),
            .valid(4): Array(Set(answers4 + extraValid4)).sorted(),
            .answer(5): Array(Set(cleanAnswers5)).sorted(),
            .valid(5): valid5,
            .answer(6): Array(Set(answers6)).sorted(),
            .valid(6): Array(Set(answers6)).sorted(),
            .answer(7): Array(Set(answers7)).sorted(),
            .valid(7): Array(Set(answers7)).sorted(),
            .lock(9): Array(Set(lock9)).sorted(),
            .lock(10): Array(Set(lock10)).sorted(),
            .lock(11): Array(Set(lock11)).sorted()
        ])
    }

    static func solveCurrentStageWord(
        _ state: RunState,
        at t: Int,
        bank: WordBank,
        config: GameConfig = .standard
    ) -> RunState {
        guard let answer = state.puzzle?.answer else { return state }
        return RunEngine.reduce(state, .guess(t: t, answer), bank: bank, config: config)
    }

    static func advanceToLock1(
        seed: UInt64 = 42,
        solveCount: Int = 3,
        bank: WordBank,
        config: GameConfig = .standard
    ) -> (state: RunState, t: Int) {
        var state = RunEngine.start(seed: seed, bank: bank, config: config)
        var t = 0
        for i in 0..<config.stage1WordCount {
            if i < solveCount {
                t += 5_000
                state = solveCurrentStageWord(state, at: t, bank: bank, config: config)
            } else {
                let deadline = state.deadlineMs ?? (t + config.stage1WordTimeMs)
                t = deadline
                state = RunEngine.reduce(state, .timeout(t: t), bank: bank, config: config)
            }
        }
        return (state, t)
    }

    static func advanceToStage3(
        seed: UInt64 = 42,
        bank: WordBank,
        config: GameConfig = .standard
    ) -> (state: RunState, t: Int) {
        var (state, t) = advanceToLock1(seed: seed, solveCount: 3, bank: bank, config: config)
        if let lockAnswer = state.lock?.answer {
            t += 1_000
            state = RunEngine.reduce(state, .lockGuess(t: t, lockAnswer), bank: bank, config: config)
        }
        t += 500
        state = RunEngine.reduce(state, .continue(t: t), bank: bank, config: config)
        for _ in 0..<config.stage2WordCount {
            t += 5_000
            state = solveCurrentStageWord(state, at: t, bank: bank, config: config)
        }
        if let lockAnswer = state.lock?.answer {
            t += 1_000
            state = RunEngine.reduce(state, .lockGuess(t: t, lockAnswer), bank: bank, config: config)
        }
        t += 500
        state = RunEngine.reduce(state, .continue(t: t), bank: bank, config: config)
        return (state, t)
    }

    static func advanceToFinal(
        seed: UInt64 = 42,
        stage3Solves: Int = 2,
        bank: WordBank,
        config: GameConfig = .standard
    ) -> (state: RunState, t: Int) {
        var (state, t) = advanceToStage3(seed: seed, bank: bank, config: config)
        for _ in 0..<stage3Solves {
            t += 4_000
            state = solveCurrentStageWord(state, at: t, bank: bank, config: config)
        }
        let deadline = state.deadlineMs ?? (t + config.stage3TotalTimeMs)
        t = deadline
        state = RunEngine.reduce(state, .timeout(t: t), bank: bank, config: config)
        t += 500
        state = RunEngine.reduce(state, .continue(t: t), bank: bank, config: config)
        return (state, t)
    }
}
