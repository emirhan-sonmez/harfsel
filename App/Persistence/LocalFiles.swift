import Foundation

@MainActor
enum LocalFiles {
    static func url(_ filename: String) throws -> URL {
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        let directory = root.appendingPathComponent("Harfsel", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(filename)
    }

    static func read<T: Decodable>(_ type: T.Type, from filename: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(contentsOf: url(filename)))
    }

    static func write<T: Encodable>(_ value: T, to filename: String) throws {
        let data = try JSONEncoder().encode(value)
        try data.write(to: url(filename), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
