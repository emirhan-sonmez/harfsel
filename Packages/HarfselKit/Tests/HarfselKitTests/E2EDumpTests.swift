import Foundation
import Testing
@testable import HarfselKit

@Test func dumpRealBankLogs() throws {
    guard let out = ProcessInfo.processInfo.environment["HARFSEL_DUMP_LOGS"] else { return }
    let bank = try WordBank.bundled()
    var logs: [[String: Any]] = []
    for seed in UInt64(1)...UInt64(12) {
        let result = BalanceBot.playRun(seed: seed * 7919, botSeed: seed, bank: bank)
        let data = try JSONEncoder().encode(result.log)
        let object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        logs.append(["log": object, "score": result.finalState.finalScore])
    }
    try JSONSerialization.data(withJSONObject: logs).write(to: URL(fileURLWithPath: out))
}
