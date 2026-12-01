public enum Scoring {
    public static func roundHalfUp(numerator: Int, denominator: Int) -> Int {
        precondition(denominator > 0)
        guard numerator > 0 else { return 0 }
        return (numerator * 2 + denominator) / (denominator * 2)
    }

    public static func wordScore(
        length: Int,
        attempt: Int,
        remainingMs: Int,
        wordTimeMs: Int,
        config: GameConfig = .standard
    ) -> Int {
        guard attempt >= 1, attempt <= config.maxAttempts else { return 0 }
        let base = config.baseScore(for: length)
        guard base > 0 else { return 0 }

        let attemptBonus = attemptBonusScore(base: base, attempt: attempt, config: config)
        let speedBonus: Int
        if wordTimeMs > 0 {
            let clampedRemaining = max(0, min(remainingMs, wordTimeMs))
            speedBonus = roundHalfUp(
                numerator: config.speedBonusMaxPercent * base * clampedRemaining,
                denominator: 100 * wordTimeMs
            )
        } else {
            speedBonus = 0
        }
        return base + attemptBonus + speedBonus
    }

    public static func stage3Score(
        length: Int,
        attempt: Int,
        config: GameConfig = .standard
    ) -> Int {
        guard attempt >= 1, attempt <= config.maxAttempts else { return 0 }
        let base = config.baseScore(for: length)
        guard base > 0 else { return 0 }
        return base + attemptBonusScore(base: base, attempt: attempt, config: config)
    }

    public static func lockValue(maxValue: Int, length: Int, revealed: Int) -> Int {
        guard length > 0, maxValue > 0 else { return 0 }
        let hidden = max(0, length - max(0, revealed))
        guard hidden > 0 else { return 0 }
        return roundHalfUp(numerator: maxValue * hidden, denominator: length)
    }

    public static func finalLevelScore(kasa: Int, level: Int) -> Int {
        guard kasa > 0 else { return 0 }
        switch level {
        case 0: return 0
        case 1: return roundHalfUp(numerator: kasa, denominator: 2)
        case 2: return kasa
        case 3: return kasa * 2
        case 4: return kasa * 4
        default: return 0
        }
    }

    public static func finalFailScore(kasa: Int, failedStep: Int) -> Int {
        guard kasa > 0 else { return 0 }
        switch failedStep {
        case 0:
            return roundHalfUp(numerator: kasa, denominator: 4)
        case 1:
            let secured = finalLevelScore(kasa: kasa, level: 1)
            return roundHalfUp(numerator: secured, denominator: 2)
        case 2:
            let secured = finalLevelScore(kasa: kasa, level: 2)
            return roundHalfUp(numerator: secured, denominator: 2)
        default:
            return 0
        }
    }

    public static func superScore(currentScore: Int, solved: Bool) -> Int {
        guard currentScore > 0 else { return 0 }
        if solved {
            return currentScore * 2
        }
        return roundHalfUp(numerator: currentScore, denominator: 2)
    }

    private static func attemptBonusScore(base: Int, attempt: Int, config: GameConfig) -> Int {
        let index = attempt - 1
        guard index >= 0, index < config.attemptBonusPercent.count else { return 0 }
        let percent = config.attemptBonusPercent[index]
        return roundHalfUp(numerator: base * percent, denominator: 100)
    }
}
