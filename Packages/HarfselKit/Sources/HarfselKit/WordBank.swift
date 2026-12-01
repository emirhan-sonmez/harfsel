import Foundation

public enum WordListKind: Hashable, Sendable, Codable, Comparable {
    case valid(Int)
    case answer(Int)
    case lock(Int)

    public var filename: String {
        switch self {
        case .valid(let length): return "valid-\(length).txt"
        case .answer(let length): return "answer-\(length).txt"
        case .lock(let length): return "lock-\(length).txt"
        }
    }

    public init?(filename: String) {
        guard filename.hasSuffix(".txt") else { return nil }
        let stem = String(filename.dropLast(4))
        let parts = stem.split(separator: "-", maxSplits: 1)
        guard parts.count == 2, let length = Int(parts[1]), length > 0 else { return nil }
        switch parts[0] {
        case "valid": self = .valid(length)
        case "answer": self = .answer(length)
        case "lock": self = .lock(length)
        default: return nil
        }
    }

    public static func < (lhs: WordListKind, rhs: WordListKind) -> Bool {
        lhs.filename < rhs.filename
    }
}

public enum WordBankError: Error, Sendable, Equatable {
    case resourcesDirectoryMissing
    case noWordListsFound
    case unreadableFile(String)
}

public struct WordBank: Sendable, Equatable {
    public let lists: [WordListKind: [String]]
    public let listsHash: String

    private let validSets: [Int: Set<String>]

    public init(lists: [WordListKind: [String]]) {
        self.lists = lists
        self.validSets = Self.buildValidSets(from: lists)
        self.listsHash = Self.hashFromLists(lists)
    }

    private init(lists: [WordListKind: [String]], listsHash: String) {
        self.lists = lists
        self.validSets = Self.buildValidSets(from: lists)
        self.listsHash = listsHash
    }

    public static func bundled() throws -> WordBank {
        guard let directory = Bundle.module.url(forResource: "words", withExtension: nil) else {
            throw WordBankError.resourcesDirectoryMissing
        }
        return try load(fromDirectory: directory)
    }

    public static func load(fromDirectory directory: URL) throws -> WordBank {
        let entries: [URL]
        do {
            entries = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil
            )
        } catch {
            throw WordBankError.resourcesDirectoryMissing
        }

        let txtFiles = entries
            .filter { $0.pathExtension == "txt" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        guard !txtFiles.isEmpty else {
            throw WordBankError.noWordListsFound
        }

        var allBytes: [UInt8] = []
        var lists: [WordListKind: [String]] = [:]

        for fileURL in txtFiles {
            let data: Data
            do {
                data = try Data(contentsOf: fileURL)
            } catch {
                throw WordBankError.unreadableFile(fileURL.lastPathComponent)
            }
            allBytes.append(contentsOf: data)

            if let kind = WordListKind(filename: fileURL.lastPathComponent),
               let content = String(data: data, encoding: .utf8) {
                let words = content
                    .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
                    .map(String.init)
                    .filter { !$0.isEmpty }
                lists[kind] = words
            }
        }

        let hash = String(SHA256.digestHex(allBytes).prefix(12))
        return WordBank(lists: lists, listsHash: hash)
    }

    public func answers(length: Int) -> [String] {
        lists[.answer(length)] ?? []
    }

    public func isValidGuess(_ word: String, length: Int) -> Bool {
        guard word.count == length else { return false }
        return validSets[length]?.contains(word) ?? false
    }

    public func lock(length: Int) -> [String] {
        lists[.lock(length)] ?? []
    }

    public func lockWords(lengths: [Int]) -> [String] {
        var result: [String] = []
        for length in lengths {
            result.append(contentsOf: lock(length: length))
        }
        return result
    }

    private static func buildValidSets(from lists: [WordListKind: [String]]) -> [Int: Set<String>] {
        var sets: [Int: Set<String>] = [:]
        for (kind, words) in lists {
            switch kind {
            case .valid(let length), .answer(let length):
                sets[length, default: []].formUnion(words)
            case .lock:
                break
            }
        }
        return sets
    }

    private static func hashFromLists(_ lists: [WordListKind: [String]]) -> String {
        let sortedKinds = lists.keys.sorted()
        var allBytes: [UInt8] = []
        for kind in sortedKinds {
            guard let words = lists[kind] else { continue }
            let serialized = words.isEmpty ? "" : words.joined(separator: "\n") + "\n"
            allBytes.append(contentsOf: serialized.utf8)
        }
        return String(SHA256.digestHex(allBytes).prefix(12))
    }
}
