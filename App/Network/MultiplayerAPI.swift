import Foundation

enum MultiplayerError: Error, Sendable {
    case configuration
    case transport(URLError.Code)
    case response(Int, String?)
    case decoding

    var retryable: Bool {
        switch self {
        case .transport: return true
        case .response(let status, _): return status == 408 || status == 429 || status >= 500
        case .configuration, .decoding: return false
        }
    }

    var message: String {
        switch self {
        case .configuration: return "Yarış bağlantısı yapılandırılamadı."
        case .transport: return "Bağlantı kurulamadı. Yeniden deneniyor."
        case .decoding: return "Sunucunun yanıtı okunamadı. Yeniden dene."
        case .response(429, _): return "Çok fazla istek gönderildi. Biraz sonra yeniden dene."
        case .response(_, "nickname"): return "Bu takma ad kabul edilmedi. Başka bir ad seç."
        case .response(_, "lists"): return "Kelime listesi değişti. Uygulamayı güncelle."
        case .response: return "İşlem tamamlanamadı. Yeniden dene."
        }
    }
}

struct TimedResponse<Value: Sendable>: Sendable {
    let value: Value
    let sentAtMs: Double
    let roundTripMs: Double
}

actor MultiplayerAPI {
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

    func join(deviceID: String, nickname: String) async throws -> TimedResponse<JoinResponse> {
        struct Body: Encodable { let deviceId: String; let nickname: String }
        return try await perform(post("v1/mp/join", Body(deviceId: deviceID, nickname: nickname)))
    }

    func lobby(ticket: String) async throws -> TimedResponse<LobbyResponse> {
        try await perform(request("v1/mp/lobby", query: [URLQueryItem(name: "ticket", value: ticket)]))
    }

    func leave(ticket: String) async throws {
        struct Body: Encodable { let ticket: String }
        _ = try await data(for: post("v1/mp/leave", Body(ticket: ticket)))
    }

    func progress(_ progress: MatchProgress) async throws -> TimedResponse<ProgressResponse> {
        try await perform(post("v1/mp/progress", progress))
    }

    func react(matchID: String, deviceID: String, reaction: String) async throws {
        struct Body: Encodable { let matchId: String; let deviceId: String; let reaction: String }
        _ = try await data(for: post("v1/mp/react", Body(matchId: matchID, deviceId: deviceID, reaction: reaction)))
    }

    func finish(_ pending: PendingMatchFinish) async throws -> MatchFinishResponse {
        let response: TimedResponse<MatchFinishResponse> = try await perform(
            post("v1/mp/finish", pending), acceptUnprocessable: true
        )
        return response.value
    }

    func result(matchID: String, deviceID: String) async throws -> TimedResponse<MatchResult> {
        try await perform(request("v1/mp/result", query: [
            URLQueryItem(name: "matchId", value: matchID), URLQueryItem(name: "deviceId", value: deviceID)
        ]))
    }

    func profile(deviceID: String) async throws -> PlayerProfile {
        let response: TimedResponse<PlayerProfile> = try await perform(request("v1/profile", query: [
            URLQueryItem(name: "deviceId", value: deviceID)
        ]))
        return response.value
    }

    func notifications(deviceID: String) async throws -> NotificationsResponse {
        let response: TimedResponse<NotificationsResponse> = try await perform(request("v1/notifications", query: [
            URLQueryItem(name: "deviceId", value: deviceID)
        ]))
        return response.value
    }

    func markNotificationsRead(deviceID: String, ids: [String]? = nil, all: Bool = false) async throws {
        struct Body: Encodable { let deviceId: String; let ids: [String]?; let all: Bool? }
        let body = all
            ? Body(deviceId: deviceID, ids: nil, all: true)
            : Body(deviceId: deviceID, ids: ids ?? [], all: nil)
        _ = try await data(for: post("v1/notifications/read", body))
    }

    private func post<Body: Encodable>(_ path: String, _ body: Body) throws -> URLRequest {
        var request = try request(path)
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    private func request(_ path: String, query: [URLQueryItem] = []) throws -> URLRequest {
        guard let baseURL,
              var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
            throw MultiplayerError.configuration
        }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw MultiplayerError.configuration }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func perform<Value: Decodable & Sendable>(
        _ request: URLRequest, acceptUnprocessable: Bool = false
    ) async throws -> TimedResponse<Value> {
        let sentAt = Date().timeIntervalSince1970 * 1000
        let start = ContinuousClock.now
        let data = try await data(for: request, acceptUnprocessable: acceptUnprocessable)
        let elapsed = start.duration(to: .now).components
        let roundTrip = Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15
        do {
            return TimedResponse(value: try JSONDecoder().decode(Value.self, from: data),
                                 sentAtMs: sentAt, roundTripMs: roundTrip)
        } catch { throw MultiplayerError.decoding }
    }

    private func data(for request: URLRequest, acceptUnprocessable: Bool = false) async throws -> Data {
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: request) }
        catch let error as URLError { throw MultiplayerError.transport(error.code) }
        catch { throw MultiplayerError.transport(.unknown) }
        guard let http = response as? HTTPURLResponse else { throw MultiplayerError.response(0, nil) }
        if (200...299).contains(http.statusCode) || (acceptUnprocessable && http.statusCode == 422) { return data }
        struct Rejection: Decodable { let reason: String? }
        let reason = (try? JSONDecoder().decode(Rejection.self, from: data))?.reason
        throw MultiplayerError.response(http.statusCode, reason)
    }
}
