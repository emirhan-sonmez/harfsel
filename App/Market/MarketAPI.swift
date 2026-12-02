import Foundation

enum MarketError: Error, Sendable {
    case configuration, decoding
    case transport(URLError.Code)
    case response(Int, String?)

    var message: String {
        switch self {
        case .configuration: "Çarşı bağlantısı yapılandırılamadı."
        case .decoding: "Çarşı yanıtı okunamadı. Yeniden dene."
        case .transport: "Çevrimdışısın. Son kaydedilen çarşı gösteriliyor."
        case .response(402, _), .response(_, "coins"): "Bu ürün için yeterli sikken yok."
        case .response(409, _), .response(_, "owned"): "Bu ürüne zaten sahipsin."
        case .response(_, "league"): "Bu çerçeve lig ödülü olarak kazanılır."
        case .response(403, _): "Önce bu ürüne sahip olmalısın."
        case .response(404, _): "Bu ürün artık bulunamıyor."
        case .response(429, _): "Biraz bekleyip yeniden dene."
        case .response: "İşlem tamamlanamadı. Yeniden dene."
        }
    }
}

struct MarketPurchase: Decodable, Sendable {
    let coins: Int
    let owned: Bool
}

struct MarketEquipment: Decodable, Sendable {
    let equipped: [String: String]
}

actor MarketAPI {
    private struct Rejection: Decodable { let reason: String? }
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

    func catalog(deviceID: String) async throws -> MarketResponse {
        try await perform(request("v1/market", query: [URLQueryItem(name: "deviceId", value: deviceID)]))
    }

    func buy(deviceID: String, itemID: String) async throws -> MarketPurchase {
        try await perform(post("v1/market/buy", deviceID: deviceID, itemID: itemID))
    }

    func equip(deviceID: String, itemID: String) async throws -> MarketEquipment {
        try await perform(post("v1/market/equip", deviceID: deviceID, itemID: itemID))
    }

    private func post(_ path: String, deviceID: String, itemID: String) throws -> URLRequest {
        struct Body: Encodable { let deviceId: String; let itemId: String }
        var value = try request(path)
        value.httpMethod = "POST"
        value.httpBody = try JSONEncoder().encode(Body(deviceId: deviceID, itemId: itemID))
        return value
    }

    private func request(_ path: String, query: [URLQueryItem] = []) throws -> URLRequest {
        guard let baseURL,
              var parts = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
            throw MarketError.configuration
        }
        if !query.isEmpty { parts.queryItems = query }
        guard let url = parts.url else { throw MarketError.configuration }
        var value = URLRequest(url: url, timeoutInterval: 10)
        value.setValue("application/json", forHTTPHeaderField: "Content-Type")
        value.setValue("application/json", forHTTPHeaderField: "Accept")
        return value
    }

    private func perform<Value: Decodable & Sendable>(_ request: URLRequest) async throws -> Value {
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: request) }
        catch let error as URLError { throw MarketError.transport(error.code) }
        catch { throw MarketError.transport(.unknown) }
        guard let http = response as? HTTPURLResponse else { throw MarketError.response(0, nil) }
        guard (200...299).contains(http.statusCode) else {
            throw MarketError.response(http.statusCode, (try? JSONDecoder().decode(Rejection.self, from: data))?.reason)
        }
        do { return try JSONDecoder().decode(Value.self, from: data) }
        catch { throw MarketError.decoding }
    }
}
