import Foundation

enum LocalFileLoad<T: Sendable>: Sendable {
    case loaded(T)
    case missing
    case unreadable
}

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

    static func load<T: Decodable & Sendable>(_ type: T.Type, from filename: String) -> LocalFileLoad<T> {
        let fileURL: URL
        do {
            fileURL = try url(filename)
        } catch {
            return .unreadable
        }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return .missing
        } catch let error as POSIXError where error.code == .ENOENT {
            return .missing
        } catch {
            return .unreadable
        }
        do {
            return .loaded(try JSONDecoder().decode(type, from: data))
        } catch {
            return .unreadable
        }
    }

    static func write<T: Encodable>(_ value: T, to filename: String) throws {
        let data = try JSONEncoder().encode(value)
        try data.write(to: url(filename), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func delete(_ filename: String) {
        guard let fileURL = try? url(filename) else { return }
        try? FileManager.default.removeItem(at: fileURL)
    }

    static func deleteAll() throws {
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        let directory = root.appendingPathComponent("Harfsel", isDirectory: true)
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        let contents = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        for item in contents {
            try FileManager.default.removeItem(at: item)
        }
    }
}
