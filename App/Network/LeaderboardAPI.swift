import Foundation
import HarfselKit

struct LeaderboardEntry: Codable, Sendable, Identifiable {
    var playerId: String? = nil
    var cosmetics: PublicCosmetics? = nil
    let rank: Int
    let nickname: String
    let score: Int
    var id: Int { rank }
}

struct LeaderboardPosition: Codable, Sendable {
    let rank: Int
    let score: Int
}

struct LeaderboardResponse: Codable, Sendable {
    var selfPlayerId: String? = nil
    let entries: [LeaderboardEntry]
    let me: LeaderboardPosition?
}

struct SubmissionResponse: Codable, Sendable {
    let score: Int?
    let rank: Int?
    let accepted: Bool
    let reason: String?
    let coinsDelta: Int?
    let coins: Int?
}

struct PendingRun: Codable, Sendable, Identifiable {
    let id: UUID
    let deviceId: String
    let nickname: String
    let log: RunLog
}

enum LeaderboardPeriod: String, CaseIterable, Identifiable, Sendable {
    case day, week, all, trophies
    var id: String { rawValue }
    var title: String {
        switch self {
        case .day: return "Bugün"
        case .week: return "Bu hafta"
        case .all: return "Tüm zamanlar"
        case .trophies: return "Kupa"
        }
    }
}

enum APIError: Error {
    case configuration
    case response(Int)
}

actor LeaderboardAPI {
    private let baseURL: URL?
    private let session: URLSession

    init(baseURL: String?) {
        let url = baseURL.flatMap(URL.init(string:))
        self.baseURL = url?.scheme == "https" && url?.host != nil ? url : nil
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 10
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    func leaderboard(period: LeaderboardPeriod, deviceID: String?) async throws -> LeaderboardResponse {
        var query = [URLQueryItem(name: "period", value: period.rawValue)]
        if let deviceID {
            query.append(URLQueryItem(name: "deviceId", value: deviceID))
        }
        let request = try request(path: "v1/leaderboard", query: query)
        let responseData = try await data(for: request)
        return try JSONDecoder().decode(LeaderboardResponse.self, from: responseData)
    }

    func submit(_ pending: PendingRun) async throws -> SubmissionResponse {
        struct Body: Encodable { let deviceId: String; let nickname: String; let log: RunLog }
        var request = try request(path: "v1/runs")
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(Body(deviceId: pending.deviceId,
                                                        nickname: pending.nickname, log: pending.log))
        let responseData = try await data(for: request, acceptUnprocessable: true)
        return try JSONDecoder().decode(SubmissionResponse.self, from: responseData)
    }

    func report(deviceID: String, playerID: String?, nickname: String?, context: String, matchID: String?, reason: String?) async throws {
        struct Body: Encodable {
            let deviceId: String
            let playerId: String?
            let nickname: String?
            let context: String
            let matchId: String?
            let reason: String?
        }
        var request = try request(path: "v1/report")
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(
            Body(deviceId: deviceID, playerId: playerID, nickname: playerID == nil ? nickname : nil,
                 context: context, matchId: matchID, reason: reason)
        )
        _ = try await data(for: request)
    }

    func deleteAccount(deviceID: String) async throws {
        struct Body: Encodable { let deviceId: String }
        var request = try request(path: "v1/me/delete")
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(Body(deviceId: deviceID))
        _ = try await data(for: request)
    }

    private func request(path: String, query: [URLQueryItem] = []) throws -> URLRequest {
        guard let baseURL,
              var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
            throw APIError.configuration
        }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw APIError.configuration }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func data(for request: URLRequest, acceptUnprocessable: Bool = false) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.response(0) }
        if (200...299).contains(http.statusCode) || (acceptUnprocessable && http.statusCode == 422) {
            return data
        }
        throw APIError.response(http.statusCode)
    }
}
