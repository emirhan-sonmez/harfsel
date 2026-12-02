public struct GameConfig: Codable, Sendable, Equatable {
    public let stage1WordCount: Int
    public let stage1WordLength: Int
    public let stage1WordTimeMs: Int
    public let stage1Threshold: Int
    public let lock1Lengths: [Int]
    public let lock1MaxValue: Int

    public let stage2WordCount: Int
    public let stage2WordLength: Int
    public let stage2WordTimeMs: Int
    public let stage2Threshold: Int
    public let lock2Lengths: [Int]
    public let lock2MaxValue: Int

    public let stage3TotalTimeMs: Int
    public let stage3Lengths: [Int]
    public let stage3SkipPenaltyMs: Int

    public let finalLadderLengths: [Int]
    public let finalLadderTimeMs: Int
    public let superWordLength: Int
    public let superWordTimeMs: Int

    public let maxAttempts: Int
    public let baseScores: [Int: Int]
    public let attemptBonusPercent: [Int]
    public let speedBonusMaxPercent: Int
    public let lockRevealIntervalMs: Int
    public let lockWrongGuessLockoutMs: Int
    public let lockClueMs: Int
    public let wordGapMs: Int
    public let lockHoldMs: Int
    public let lockHoldCapMs: Int
    public let eliminatedKeepsKasa: Bool

    public static let standard = GameConfig()

    public init(
        stage1WordCount: Int = 3,
        stage1WordLength: Int = 4,
        stage1WordTimeMs: Int = 45_000,
        stage1Threshold: Int = 330,
        lock1Lengths: [Int] = [9, 10],
        lock1MaxValue: Int = 300,
        stage2WordCount: Int = 3,
        stage2WordLength: Int = 5,
        stage2WordTimeMs: Int = 60_000,
        stage2Threshold: Int = 570,
        lock2Lengths: [Int] = [10, 11],
        lock2MaxValue: Int = 450,
        stage3TotalTimeMs: Int = 120_000,
        stage3Lengths: [Int] = [4, 5],
        stage3SkipPenaltyMs: Int = 5_000,
        finalLadderLengths: [Int] = [4, 5, 6],
        finalLadderTimeMs: Int = 90_000,
        superWordLength: Int = 7,
        superWordTimeMs: Int = 60_000,
        maxAttempts: Int = 5,
        baseScores: [Int: Int] = [4: 100, 5: 150],
        attemptBonusPercent: [Int] = [60, 45, 30, 15, 0],
        speedBonusMaxPercent: Int = 40,
        lockRevealIntervalMs: Int = 1_500,
        lockWrongGuessLockoutMs: Int = 2_000,
        lockClueMs: Int = 3_000,
        wordGapMs: Int = 1_800,
        lockHoldMs: Int = 800,
        lockHoldCapMs: Int = 10_000,
        eliminatedKeepsKasa: Bool = true
    ) {
        self.stage1WordCount = stage1WordCount
        self.stage1WordLength = stage1WordLength
        self.stage1WordTimeMs = stage1WordTimeMs
        self.stage1Threshold = stage1Threshold
        self.lock1Lengths = lock1Lengths
        self.lock1MaxValue = lock1MaxValue
        self.stage2WordCount = stage2WordCount
        self.stage2WordLength = stage2WordLength
        self.stage2WordTimeMs = stage2WordTimeMs
        self.stage2Threshold = stage2Threshold
        self.lock2Lengths = lock2Lengths
        self.lock2MaxValue = lock2MaxValue
        self.stage3TotalTimeMs = stage3TotalTimeMs
        self.stage3Lengths = stage3Lengths
        self.stage3SkipPenaltyMs = stage3SkipPenaltyMs
        self.finalLadderLengths = finalLadderLengths
        self.finalLadderTimeMs = finalLadderTimeMs
        self.superWordLength = superWordLength
        self.superWordTimeMs = superWordTimeMs
        self.maxAttempts = maxAttempts
        self.baseScores = baseScores
        self.attemptBonusPercent = attemptBonusPercent
        self.speedBonusMaxPercent = speedBonusMaxPercent
        self.lockRevealIntervalMs = lockRevealIntervalMs
        self.lockWrongGuessLockoutMs = lockWrongGuessLockoutMs
        self.lockClueMs = lockClueMs
        self.wordGapMs = wordGapMs
        self.lockHoldMs = lockHoldMs
        self.lockHoldCapMs = lockHoldCapMs
        self.eliminatedKeepsKasa = eliminatedKeepsKasa
    }

    public static func forVersion(_ v: Int) -> GameConfig {
        switch v {
        case 1:
            return GameConfig(
                stage1WordCount: 5,
                stage1Threshold: 550,
                stage2WordCount: 5,
                stage2Threshold: 950,
                wordGapMs: 0,
                lockHoldMs: 0,
                eliminatedKeepsKasa: false
            )
        case 2:
            return GameConfig(
                stage1WordCount: 5,
                stage1Threshold: 550,
                stage2WordCount: 5,
                stage2Threshold: 950,
                lockHoldMs: 0,
                eliminatedKeepsKasa: false
            )
        default:
            return .standard
        }
    }

    public func stageWordCount(stage: Int) -> Int {
        stage == 1 ? stage1WordCount : stage2WordCount
    }

    public func stageWordLength(stage: Int) -> Int {
        stage == 1 ? stage1WordLength : stage2WordLength
    }

    public func stageWordTimeMs(stage: Int) -> Int {
        stage == 1 ? stage1WordTimeMs : stage2WordTimeMs
    }

    public func stageThreshold(stage: Int) -> Int {
        stage == 1 ? stage1Threshold : stage2Threshold
    }

    public func lockLengths(stage: Int) -> [Int] {
        stage == 1 ? lock1Lengths : lock2Lengths
    }

    public func lockMaxValue(stage: Int) -> Int {
        stage == 1 ? lock1MaxValue : lock2MaxValue
    }

    public func baseScore(for length: Int) -> Int {
        baseScores[length] ?? 0
    }
}
