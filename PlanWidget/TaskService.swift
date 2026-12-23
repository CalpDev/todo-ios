import Foundation

struct TaskItem: Codable, Hashable {
    let id: Int
    let title: String
    let reason: String
    let due: String?
    let minutes: Int?

    static let sample = TaskItem(
        id: 0,
        title: "Örnek görev: Raporu gözden geçir",
        reason: "Örnek veri – sunucu ayarlanmadı",
        due: "Bugün 17:00",
        minutes: 25
    )
}

enum TaskLoadError: Error {
    case notHTTPS
    case invalidURL
    case timeout
    case network
    case unauthorized
    case server(Int)
    case badResponse

    /// Short Turkish message shown in the widget.
    var message: String {
        switch self {
        case .notHTTPS: return "Yalnızca https adresi"
        case .invalidURL: return "Geçersiz adres"
        case .timeout: return "Zaman aşımı"
        case .network: return "Bağlantı hatası"
        case .unauthorized: return "Yetkisiz erişim"
        case .server(let code): return "Sunucu hatası (\(code))"
        case .badResponse: return "Geçersiz yanıt"
        }
    }
}

enum TaskService {
    /// Builds `{url}/api/widget/next`, accepting only https URLs with a host.
    static func endpoint(from raw: String) throws -> URL {
        var base = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }

        guard let baseURL = URL(string: base), let scheme = baseURL.scheme?.lowercased() else {
            throw TaskLoadError.invalidURL
        }
        guard scheme == "https" else { throw TaskLoadError.notHTTPS }
        guard let host = baseURL.host, !host.isEmpty,
              let url = URL(string: base + "/api/widget/next") else {
            throw TaskLoadError.invalidURL
        }
        return url
    }

    static func fetchNext(serverURL: String, token: String) async throws -> TaskItem {
        let url = try endpoint(from: serverURL)

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 10
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .timedOut {
            throw TaskLoadError.timeout
        } catch {
            throw TaskLoadError.network
        }

        guard let http = response as? HTTPURLResponse else { throw TaskLoadError.badResponse }
        switch http.statusCode {
        case 200...299: break
        case 401, 403: throw TaskLoadError.unauthorized
        default: throw TaskLoadError.server(http.statusCode)
        }

        do {
            return try JSONDecoder().decode(TaskItem.self, from: data)
        } catch {
            throw TaskLoadError.badResponse
        }
    }
}
