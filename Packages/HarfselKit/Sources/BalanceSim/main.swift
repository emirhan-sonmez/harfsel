import Foundation
import HarfselKit

struct SimSummary {
    let label: String
    let runs: Int
    let stage1PassRate: Double
    let stage2PassOfAll: Double
    let stage2PassOfStage1: Double
    let avgStage1: Double
    let avgStage2: Double
    let avgStage3: Double
    let avgKasa: Double
    let avgFinalScore: Double
    let p25Final: Int
    let p50Final: Int
    let p75Final: Int
    let p90Final: Int
    let stage1Scores: [Int]
    let stage2Scores: [Int]
}

func runSimulation(
    label: String,
    runs: Int,
    bank: WordBank,
    config: GameConfig,
    makeBotConfig: (inout SeededRandom) -> BalanceBotConfig
) -> SimSummary {
    var metaRng = SeededRandom(seed: 9_876_543)
    var stage1Passes = 0
    var stage2Passes = 0
    var stage1Scores: [Int] = []
    var stage2Scores: [Int] = []
    var stage3Scores: [Int] = []
    var kasas: [Int] = []
    var finals: [Int] = []

    stage1Scores.reserveCapacity(runs)
    kasas.reserveCapacity(runs)
    finals.reserveCapacity(runs)

    for i in 0..<runs {
        let botConfig = makeBotConfig(&metaRng)
        let seed = UInt64(100_000 + i)
        let botSeed = UInt64(900_000 + i)
        let result = BalanceBot.playRun(
            seed: seed,
            botSeed: botSeed,
            bank: bank,
            config: config,
            botConfig: botConfig
        )
        let st = result.finalState
        stage1Scores.append(st.stageScores[0])
        if result.passedStage1 {
            stage1Passes += 1
            stage2Scores.append(st.stageScores[1])
        }
        if result.passedStage2 {
            stage2Passes += 1
            stage3Scores.append(st.stageScores[2])
        }
        kasas.append(st.kasa)
        finals.append(st.finalScore)
    }

    let sortedFinals = finals.sorted()
    func pct(_ sorted: [Int], _ p: Double) -> Int {
        guard !sorted.isEmpty else { return 0 }
        let idx = min(sorted.count - 1, max(0, Int(Double(sorted.count - 1) * p)))
        return sorted[idx]
    }
    func avg(_ values: [Int]) -> Double {
        guard !values.isEmpty else { return 0 }
        return Double(values.reduce(0, +)) / Double(values.count)
    }

    return SimSummary(
        label: label,
        runs: runs,
        stage1PassRate: Double(stage1Passes) / Double(runs),
        stage2PassOfAll: Double(stage2Passes) / Double(runs),
        stage2PassOfStage1: stage1Passes > 0 ? Double(stage2Passes) / Double(stage1Passes) : 0,
        avgStage1: avg(stage1Scores),
        avgStage2: avg(stage2Scores),
        avgStage3: avg(stage3Scores),
        avgKasa: avg(kasas),
        avgFinalScore: avg(finals),
        p25Final: pct(sortedFinals, 0.25),
        p50Final: pct(sortedFinals, 0.50),
        p75Final: pct(sortedFinals, 0.75),
        p90Final: pct(sortedFinals, 0.90),
        stage1Scores: stage1Scores,
        stage2Scores: stage2Scores
    )
}

func formatPct(_ value: Double) -> String {
    String(format: "%.1f%%", value * 100.0)
}

func printSummary(_ s: SimSummary) {
    print("=== \(s.label) (N=\(s.runs)) ===")
    print("Stage 1 pass rate: \(formatPct(s.stage1PassRate)) (avg score: \(String(format: "%.1f", s.avgStage1)))")
    print("Stage 2 pass rate (overall): \(formatPct(s.stage2PassOfAll)), (of stage 1 passers): \(formatPct(s.stage2PassOfStage1)) (avg score: \(String(format: "%.1f", s.avgStage2)))")
    print("Stage 3 avg score (among reachers): \(String(format: "%.1f", s.avgStage3))")
    print("Average kasa: \(String(format: "%.1f", s.avgKasa))")
    print("Final score: avg=\(String(format: "%.1f", s.avgFinalScore)) p25=\(s.p25Final) p50=\(s.p50Final) p75=\(s.p75Final) p90=\(s.p90Final)")
}

func printThresholdSweep(_ label: String, scores: [Int], thresholds: [Int]) {
    guard !scores.isEmpty else { return }
    print("-- Threshold sweep for \(label) (N=\(scores.count)) --")
    for t in thresholds {
        let passed = scores.filter { $0 >= t }.count
        let rate = Double(passed) / Double(scores.count)
        print("  threshold=\(t): pass=\(formatPct(rate))")
    }
}

let args = CommandLine.arguments
var runs = 2_000
if let idx = args.firstIndex(of: "--runs"), idx + 1 < args.count, let parsed = Int(args[idx + 1]), parsed > 0 {
    runs = parsed
}

let bank: WordBank
let bankSource: String
if let bundled = try? WordBank.bundled() {
    bank = bundled
    bankSource = "bundled (\(bundled.listsHash))"
} else {
    bank = SyntheticBank.make()
    bankSource = "synthetic fixture (\(bank.listsHash))"
}

print("Harfsel BalanceSim | bank=\(bankSource) | runs=\(runs)")

let averageSummary = runSimulation(
    label: "Average Player (skill=0.55, think=5500ms)",
    runs: runs,
    bank: bank,
    config: .standard
) { _ in
    BalanceBotConfig(baseThinkTimeMs: 5_500, skill: 0.55, riskTolerance: 0.55)
}
printSummary(averageSummary)
printThresholdSweep("Stage 1 (Average)", scores: averageSummary.stage1Scores, thresholds: [450, 500, 525, 550, 600, 650, 700])
printThresholdSweep("Stage 2 (Average, conditional on S1)", scores: averageSummary.stage2Scores, thresholds: [850, 900, 950, 1000, 1050, 1100, 1150, 1200, 1250])

let mixedSummary = runSimulation(
    label: "Mixed Population (skill=0.25..0.85, think=3500..8000ms)",
    runs: runs,
    bank: bank,
    config: .standard
) { rng in
    let u1 = Double(rng.next() >> 11) / Double(UInt64(1) << 53)
    let u2 = Double(rng.next() >> 11) / Double(UInt64(1) << 53)
    let u3 = Double(rng.next() >> 11) / Double(UInt64(1) << 53)
    return BalanceBotConfig(
        baseThinkTimeMs: 3_500 + Int(u2 * 4_500.0),
        skill: 0.25 + u1 * 0.60,
        riskTolerance: 0.25 + u3 * 0.55
    )
}
printSummary(mixedSummary)
printThresholdSweep("Stage 1 (Mixed)", scores: mixedSummary.stage1Scores, thresholds: [450, 500, 525, 550, 600, 650, 700])
printThresholdSweep("Stage 2 (Mixed, conditional on S1)", scores: mixedSummary.stage2Scores, thresholds: [850, 900, 950, 1000, 1050, 1100, 1150, 1200, 1250])
