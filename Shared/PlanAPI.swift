import Foundation

// MARK: - Origin & Errors

struct WebOrigin: Equatable, Hashable {
    let scheme: String
    let host: String
    let port: Int

    init?(url: URL) {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let rawScheme = comps.scheme?.lowercased(),
              rawScheme == "https" || rawScheme == "http",
              let rawHost = comps.host?.lowercased(),
              !rawHost.isEmpty else {
            return nil
        }
        self.scheme = rawScheme
        let defaultPort = (rawScheme == "https") ? 443 : 80
        self.host = rawHost
        self.port = comps.port ?? defaultPort
    }

    var serialized: String {
        let defaultPort = (scheme == "https") ? 443 : 80
        let formattedHost = (host.contains(":") && !host.hasPrefix("[")) ? "[\(host)]" : host
        if port == defaultPort {
            return "\(scheme)://\(formattedHost)"
        }
        return "\(scheme)://\(formattedHost):\(port)"
    }
}

enum PlanAPIError: Error, Equatable {
    case emptyURL
    case emptyToken
    case notHTTPS
    case invalidURL
    case timeout
    case network
    case unauthorized
    case notFound
    case server(Int)
    case badResponse

    /// Short Turkish message suitable for compact widgets.
    var shortMessage: String {
        switch self {
        case .emptyURL: return "Adres boş"
        case .emptyToken: return "Anahtar boş"
        case .notHTTPS: return "Yalnızca https adresi"
        case .invalidURL: return "Geçersiz adres"
        case .timeout: return "Zaman aşımı"
        case .network: return "Bağlantı hatası"
        case .unauthorized: return "Yetkisiz erişim"
        case .notFound: return "Bulunamadı (404)"
        case .server(let code): return "Sunucu hatası (\(code))"
        case .badResponse: return "Geçersiz yanıt"
        }
    }

    /// Detailed Turkish message suitable for app setup and settings screens.
    var detailedMessage: String {
        switch self {
        case .emptyURL:
            return "Lütfen sunucu adresini girin."
        case .emptyToken:
            return "Lütfen erişim anahtarını girin."
        case .notHTTPS:
            return "Yalnızca https:// ile başlayan güvenli sunucu adresleri kabul edilir."
        case .invalidURL:
            return "Sunucu adresi geçersiz. Örnek: https://plan.ornek.com"
        case .timeout:
            return "Sunucu zamanında yanıt vermedi (zaman aşımı)."
        case .network:
            return "Sunucuya bağlanılamadı. Adresi ve internet bağlantınızı kontrol edin."
        case .unauthorized:
            return "Erişim anahtarı geçersiz veya yetkisiz (401/403)."
        case .notFound:
            return "Sunucu doğrulama uç noktası bulunamadı (404). Adresi kontrol edin."
        case .server(let code):
            return "Sunucu hatası oluştu (HTTP \(code))."
        case .badResponse:
            return "Sunucudan beklenen yanıt alınamadı. Adresin doğru olduğundan emin olun."
        }
    }
}

// MARK: - API Models

struct ActiveTask: Codable, Hashable {
    let id: Int
    let title: String
    let reason: String
    let due: String?
    let minutes: Int?

    static let sample = ActiveTask(
        id: 0,
        title: "Örnek görev: Raporu gözden geçir",
        reason: "Örnek veri – sunucu ayarlanmadı",
        due: "Bugün 17:00",
        minutes: 25
    )
}

struct NextTaskPayload: Decodable, Hashable {
    let id: Int?
    let title: String?
    let reason: String?
    let due: String?
    let minutes: Int?

    private enum CodingKeys: String, CodingKey {
        case id, title, reason, due, minutes
    }

    init(id: Int?, title: String?, reason: String?, due: String?, minutes: Int?) {
        self.id = id
        self.title = title
        self.reason = reason
        self.due = due
        self.minutes = minutes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try? c.decodeIfPresent(Int.self, forKey: .id)
        self.title = try? c.decodeIfPresent(String.self, forKey: .title)
        self.reason = try? c.decodeIfPresent(String.self, forKey: .reason)
        self.due = try? c.decodeIfPresent(String.self, forKey: .due)
        self.minutes = try? c.decodeIfPresent(Int.self, forKey: .minutes)
    }

    var activeTask: ActiveTask? {
        guard let id = id,
              let cleanTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines),
              !cleanTitle.isEmpty else {
            return nil
        }
        return ActiveTask(
            id: id,
            title: cleanTitle,
            reason: reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            due: due?.trimmingCharacters(in: .whitespacesAndNewlines),
            minutes: minutes
        )
    }

    var emptyReason: String {
        if let clean = reason?.trimmingCharacters(in: .whitespacesAndNewlines), !clean.isEmpty {
            return clean
        }
        return "Sırada görev yok"
    }
}

struct CalendarItem: Decodable, Hashable {
    enum Kind: Hashable {
        case event
        case taskBlock
        case taskDue
        case other(String)

        init(raw: String?) {
            switch raw {
            case "event": self = .event
            case "task_block": self = .taskBlock
            case "task_due": self = .taskDue
            default: self = .other(raw ?? "")
            }
        }
    }

    let rawType: String
    let title: String
    let start: String?
    let end: String?
    let allDay: Bool
    let date: String?
    let time: String?
    let done: Bool
    let conflict: Bool

    var kind: Kind { Kind(raw: rawType) }

    private enum CodingKeys: String, CodingKey {
        case type
        case title
        case start
        case end
        case allDay = "all_day"
        case date
        case time
        case done
        case conflict
    }

    init(
        rawType: String,
        title: String,
        start: String? = nil,
        end: String? = nil,
        allDay: Bool = false,
        date: String? = nil,
        time: String? = nil,
        done: Bool = false,
        conflict: Bool = false
    ) {
        self.rawType = rawType
        self.title = title
        self.start = start
        self.end = end
        self.allDay = allDay
        self.date = date
        self.time = time
        self.done = done
        self.conflict = conflict
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.rawType = Self.decodeFlexibleString(c, forKey: .type) ?? ""
        let rawTitle = Self.decodeFlexibleString(c, forKey: .title)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        self.title = (rawTitle?.isEmpty == false) ? rawTitle! : "(Başlıksız)"
        self.start = Self.decodeFlexibleString(c, forKey: .start)
        self.end = Self.decodeFlexibleString(c, forKey: .end)
        self.allDay = Self.decodeFlexibleBool(c, forKey: .allDay)
        self.date = Self.decodeFlexibleString(c, forKey: .date)
        self.time = Self.decodeFlexibleString(c, forKey: .time)
        self.done = Self.decodeFlexibleBool(c, forKey: .done)
        self.conflict = Self.decodeFlexibleBool(c, forKey: .conflict)
    }

    private static func decodeFlexibleString(
        _ c: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> String? {
        guard c.contains(key) else { return nil }
        if (try? c.decodeNil(forKey: key)) == true { return nil }
        if let str = try? c.decode(String.self, forKey: key) { return str }
        if let intVal = try? c.decode(Int.self, forKey: key) { return String(intVal) }
        if let dblVal = try? c.decode(Double.self, forKey: key) { return String(dblVal) }
        return nil
    }

    private static func decodeFlexibleBool(
        _ c: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> Bool {
        guard c.contains(key) else { return false }
        if (try? c.decodeNil(forKey: key)) == true { return false }
        if let b = try? c.decode(Bool.self, forKey: key) { return b }
        if let i = try? c.decode(Int.self, forKey: key) { return i != 0 }
        if let s = try? c.decode(String.self, forKey: key) {
            let lower = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return !lower.isEmpty && lower != "false" && lower != "0" && lower != "no"
        }
        return false
    }
}

private struct LossyDecodable<T: Decodable>: Decodable {
    let value: T?

    init(from decoder: Decoder) throws {
        self.value = try? T(from: decoder)
    }
}

private struct CalendarEnvelope: Decodable {
    let items: [CalendarItem]

    private enum CodingKeys: String, CodingKey {
        case items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let wrapped = try? c.decodeIfPresent([LossyDecodable<CalendarItem>].self, forKey: .items) {
            self.items = wrapped.compactMap { $0.value }
        } else {
            self.items = []
        }
    }
}

// MARK: - Istanbul Date & Turkish Text Helpers

enum PlanDateHelper {
    static let turkishLocale = Locale(identifier: "tr_TR")
    static let posixLocale = Locale(identifier: "en_US_POSIX")

    static var istanbulTimeZone: TimeZone {
        TimeZone(identifier: "Europe/Istanbul") ?? TimeZone(secondsFromGMT: 3 * 3600)!
    }

    static var istanbulCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = istanbulTimeZone
        cal.locale = turkishLocale
        cal.firstWeekday = 2
        return cal
    }

    static func yyyyMMdd(from date: Date) -> String {
        let df = makeFormatter("yyyy-MM-dd")
        return df.string(from: date)
    }

    static func formatHHmm(_ date: Date) -> String {
        let df = makeFormatter("HH:mm")
        return df.string(from: date)
    }

    static func formatShortTurkishDate(_ date: Date) -> String {
        let df = DateFormatter()
        df.calendar = istanbulCalendar
        df.timeZone = istanbulTimeZone
        df.locale = turkishLocale
        df.dateFormat = "d MMM"
        return df.string(from: date)
    }

    static func parseDay(_ raw: String?) -> Date? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              trimmed.count >= 10 else {
            return nil
        }
        let prefix = String(trimmed.prefix(10))
        let df = makeFormatter("yyyy-MM-dd")
        guard let parsed = df.date(from: prefix) else { return nil }
        return istanbulCalendar.startOfDay(for: parsed)
    }

    static func resolvedStartDate(for item: CalendarItem, defaultDayYMD: String? = nil) -> Date? {
        if item.allDay { return nil }

        let fallbackDay = extractYMD(item.date) ?? extractYMD(item.start) ?? defaultDayYMD

        if let s = item.start?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
            if let dt = parseDateTime(s, fallbackDayYMD: fallbackDay) {
                return dt
            }
        }

        if let t = item.time?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
            if let dt = parseTimeOnly(t, dayYMD: fallbackDay) {
                return dt
            }
        }

        return nil
    }

    static func resolvedEndDate(for item: CalendarItem, defaultDayYMD: String? = nil) -> Date? {
        if item.allDay { return nil }
        guard let e = item.end?.trimmingCharacters(in: .whitespacesAndNewlines), !e.isEmpty else {
            return nil
        }
        let fallbackDay = extractYMD(item.date) ?? extractYMD(item.start) ?? defaultDayYMD
        return parseDateTime(e, fallbackDayYMD: fallbackDay)
    }

    static func isEffectivelyAllDay(_ item: CalendarItem, defaultDayYMD: String? = nil) -> Bool {
        if item.allDay { return true }
        return resolvedStartDate(for: item, defaultDayYMD: defaultDayYMD) == nil
    }

    static func resolvedDayStart(for item: CalendarItem, defaultDayYMD: String? = nil) -> Date? {
        if let start = resolvedStartDate(for: item, defaultDayYMD: defaultDayYMD) {
            return istanbulCalendar.startOfDay(for: start)
        }
        if let d = parseDay(item.date) { return d }
        if let d = parseDay(item.start) { return d }
        if let d = parseDay(defaultDayYMD) { return d }
        return nil
    }

    static func turkishContains(_ text: String, keyword: String) -> Bool {
        let cleanKeyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanKeyword.isEmpty { return true }
        let foldedText = text.precomposedStringWithCanonicalMapping.lowercased(with: turkishLocale)
        let foldedKeyword = cleanKeyword.precomposedStringWithCanonicalMapping.lowercased(with: turkishLocale)
        return foldedText.contains(foldedKeyword)
    }

    // MARK: Private parsing helpers

    private static func makeFormatter(_ format: String) -> DateFormatter {
        let df = DateFormatter()
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = istanbulTimeZone
        df.calendar = cal
        df.timeZone = istanbulTimeZone
        df.locale = posixLocale
        df.dateFormat = format
        return df
    }

    private static func extractYMD(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              trimmed.count >= 10 else {
            return nil
        }
        let candidate = String(trimmed.prefix(10))
        return makeFormatter("yyyy-MM-dd").date(from: candidate) != nil ? candidate : nil
    }

    private static func parseDateTime(_ raw: String, fallbackDayYMD: String?) -> Date? {
        // Reject pure YYYY-MM-DD (date-only has no time component).
        if raw.count == 10 && makeFormatter("yyyy-MM-dd").date(from: raw) != nil {
            return nil
        }

        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = isoFrac.date(from: raw) { return d }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: raw) { return d }

        for fmt in [
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy-MM-dd'T'HH:mm",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd HH:mm"
        ] {
            if let d = makeFormatter(fmt).date(from: raw) {
                return d
            }
        }

        return parseTimeOnly(raw, dayYMD: fallbackDayYMD)
    }

    private static func parseTimeOnly(_ rawTime: String, dayYMD: String?) -> Date? {
        guard let day = dayYMD else { return nil }
        for fmt in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm"] {
            if let d = makeFormatter(fmt).date(from: "\(day)T\(rawTime)") {
                return d
            }
        }
        return nil
    }
}

// MARK: - Shared Networking

enum PlanAPI {
    /// Validates and normalizes an https server base URL (stripping trailing slashes).
    static func validatedComponents(from raw: String) throws -> URLComponents {
        var base = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty else { throw PlanAPIError.emptyURL }
        while base.hasSuffix("/") { base.removeLast() }
        guard !base.isEmpty else { throw PlanAPIError.invalidURL }

        if base.lowercased().hasPrefix("http://") {
            throw PlanAPIError.notHTTPS
        }
        guard base.contains("://") else {
            throw PlanAPIError.notHTTPS
        }

        guard var comps = URLComponents(string: base),
              let scheme = comps.scheme?.lowercased() else {
            throw PlanAPIError.invalidURL
        }
        guard scheme == "https" else {
            throw PlanAPIError.notHTTPS
        }
        guard let host = comps.host, !host.isEmpty else {
            throw PlanAPIError.invalidURL
        }
        guard comps.user == nil,
              comps.password == nil,
              comps.query == nil,
              comps.fragment == nil else {
            throw PlanAPIError.invalidURL
        }

        comps.scheme = "https"
        comps.host = host.lowercased()
        while comps.path.hasSuffix("/") && !comps.path.isEmpty {
            comps.path.removeLast()
        }

        guard let url = comps.url, WebOrigin(url: url) != nil else {
            throw PlanAPIError.invalidURL
        }
        return comps
    }

    static func normalizeBaseURL(_ raw: String) throws -> String {
        let comps = try validatedComponents(from: raw)
        guard var result = comps.url?.absoluteString else {
            throw PlanAPIError.invalidURL
        }
        while result.hasSuffix("/") { result.removeLast() }
        return result
    }

    /// Builds `{url}/` for the main WKWebView screen.
    static func webRootURL(from raw: String) throws -> URL {
        var comps = try validatedComponents(from: raw)
        if comps.path.isEmpty {
            comps.path = "/"
        } else if !comps.path.hasSuffix("/") {
            comps.path += "/"
        }
        guard let url = comps.url else { throw PlanAPIError.invalidURL }
        return url
    }

    /// Builds `{url}/api/v1/...` safely via URLComponents.
    static func endpointURL(
        base raw: String,
        apiPath: String,
        queryItems: [URLQueryItem]? = nil
    ) throws -> URL {
        var comps = try validatedComponents(from: raw)
        let cleanSuffix = apiPath.hasPrefix("/") ? apiPath : ("/" + apiPath)
        comps.path = comps.path + cleanSuffix
        comps.queryItems = queryItems
        guard let url = comps.url else { throw PlanAPIError.invalidURL }
        return url
    }

    /// Verifies server URL and Bearer access key against `GET {url}/api/v1/settings`.
    /// Returns the normalized server URL on success.
    static func verifySettings(serverURL: String, token: String) async throws -> String {
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty else { throw PlanAPIError.emptyToken }
        let normalizedBase = try normalizeBaseURL(serverURL)
        let url = try endpointURL(base: normalizedBase, apiPath: "/api/v1/settings")

        let (data, http) = try await performRequest(
            url: url,
            method: "GET",
            token: cleanToken
        )

        if http.statusCode != 204 || !data.isEmpty {
            guard (try? JSONSerialization.jsonObject(with: data)) != nil else {
                throw PlanAPIError.badResponse
            }
        }
        return normalizedBase
    }

    /// Fetches `GET {url}/api/v1/widget/next`.
    static func fetchNextTask(serverURL: String, token: String) async throws -> NextTaskPayload {
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty else { throw PlanAPIError.emptyToken }
        let url = try endpointURL(base: serverURL, apiPath: "/api/v1/widget/next")

        let (data, _) = try await performRequest(
            url: url,
            method: "GET",
            token: cleanToken
        )

        do {
            return try JSONDecoder().decode(NextTaskPayload.self, from: data)
        } catch {
            throw PlanAPIError.badResponse
        }
    }

    /// Marks a task done via `POST {url}/api/v1/tasks/{id}/done` with an `Idempotency-Key` header.
    static func markTaskDone(
        serverURL: String,
        token: String,
        taskID: Int,
        idempotencyKey: String = UUID().uuidString.lowercased()
    ) async throws {
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty else { throw PlanAPIError.emptyToken }
        let url = try endpointURL(base: serverURL, apiPath: "/api/v1/tasks/\(taskID)/done")

        _ = try await performRequest(
            url: url,
            method: "POST",
            token: cleanToken,
            extraHeaders: ["Idempotency-Key": idempotencyKey]
        )
    }

    /// Fetches `GET {url}/api/v1/calendar?from=YYYY-MM-DD&to=YYYY-MM-DD`.
    static func fetchCalendar(
        serverURL: String,
        token: String,
        from: String,
        to: String
    ) async throws -> [CalendarItem] {
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty else { throw PlanAPIError.emptyToken }
        let url = try endpointURL(
            base: serverURL,
            apiPath: "/api/v1/calendar",
            queryItems: [
                URLQueryItem(name: "from", value: from),
                URLQueryItem(name: "to", value: to)
            ]
        )

        let (data, _) = try await performRequest(
            url: url,
            method: "GET",
            token: cleanToken
        )

        do {
            let envelope = try JSONDecoder().decode(CalendarEnvelope.self, from: data)
            return envelope.items
        } catch {
            throw PlanAPIError.badResponse
        }
    }

    // MARK: - Private HTTP execution (ephemeral, no URLCache, never logs credentials)

    private static func makeUncachedSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 10
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }

    private static func performRequest(
        url: URL,
        method: String,
        token: String,
        extraHeaders: [String: String] = [:]
    ) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 10
        )
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (header, value) in extraHeaders {
            request.setValue(value, forHTTPHeaderField: header)
        }

        let session = makeUncachedSession()
        defer { session.finishTasksAndInvalidate() }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .timedOut {
            throw PlanAPIError.timeout
        } catch {
            throw PlanAPIError.network
        }

        guard let http = response as? HTTPURLResponse else {
            throw PlanAPIError.badResponse
        }

        switch http.statusCode {
        case 200...299:
            return (data, http)
        case 401, 403:
            throw PlanAPIError.unauthorized
        case 404:
            throw PlanAPIError.notFound
        default:
            throw PlanAPIError.server(http.statusCode)
        }
    }
}
