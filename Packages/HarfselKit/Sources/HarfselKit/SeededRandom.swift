public struct SeededRandom: Sendable, Codable, Equatable {
    public private(set) var state: UInt64

    public init(seed: UInt64) {
        self.state = seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    public mutating func pick(count: Int) -> Int {
        precondition(count > 0)
        return Int(next() % UInt64(count))
    }

    public mutating func permutation(_ n: Int) -> [Int] {
        guard n > 0 else { return [] }
        var result = Array(0..<n)
        guard n > 1 else { return result }
        var i = n - 1
        while i > 0 {
            let j = Int(next() % UInt64(i + 1))
            result.swapAt(i, j)
            i -= 1
        }
        return result
    }
}
