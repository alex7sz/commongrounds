import Foundation

enum APIError: Error, LocalizedError {
    case invalidResponse
    case http(status: Int, body: Data)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "The server sent an unexpected response."
        case .http(let status, _):
            if let detail { return detail }
            switch status {
            case 401: return "Please log in again."
            case 429: return "Too many attempts. Try again in a minute."
            case 500...: return "Something went wrong on our side. Please try again."
            default: return "That didn't work. Please check your details and try again."
            }
        }
    }
}

/// Empty payload for endpoints that return 204 No Content.
struct EmptyResponse: Decodable {}

struct APIClient {
    let baseURL: URL
    let tokenProvider: () -> String?
    let session: URLSession

    init(baseURL: URL, tokenProvider: @escaping () -> String?, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.tokenProvider = tokenProvider
        self.session = session
    }

    func websocketURL(_ path: String) -> URL? {
        guard var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false),
              let token = tokenProvider() else { return nil }
        components.scheme = components.scheme == "https" ? "wss" : "ws"
        components.queryItems = (components.queryItems ?? []) + [URLQueryItem(name: "token", value: token)]
        return components.url
    }

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .iso8601WithFractionalFallback
        return d
    }()

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    /// `path` may include a query string, e.g. "/communities/nearby?lat=1&lon=2".
    func request<T: Decodable>(_ path: String, method: String = "GET", body: Encodable? = nil) async throws -> T {
        guard let url = URL(string: baseURL.absoluteString + path) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.httpMethod = method
        if let token = tokenProvider() {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try Self.encoder.encode(AnyEncodable(body))
        }
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.http(status: http.statusCode, body: data)
        }
        if data.isEmpty, T.self == EmptyResponse.self {
            return EmptyResponse() as! T
        }
        return try Self.decoder.decode(T.self, from: data)
    }

    /// Uploads one image as multipart/form-data (field "file", plus optional width/height).
    func upload<T: Decodable>(_ path: String, method: String = "POST", jpeg: Data, width: Int?, height: Int?) async throws -> T {
        guard let url = URL(string: baseURL.absoluteString + path) else { throw URLError(.badURL) }
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        if let width { field("width", String(width)) }
        if let height { field("height", String(height)) }
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"photo.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
        body.append(jpeg)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))

        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        if let token = tokenProvider() { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await session.upload(for: req, from: body)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw APIError.http(status: http.statusCode, body: data) }
        return try Self.decoder.decode(T.self, from: data)
    }

    /// For endpoints that answer 204 No Content.
    func send(_ path: String, method: String = "POST", body: Encodable? = nil) async throws {
        let _: EmptyResponse = try await request(path, method: method, body: body)
    }
}

extension APIError {
    var isUnauthorized: Bool {
        if case .http(401, _) = self { return true }
        return false
    }

    /// The backend's `detail` message for showing to the user: a plain string, or the first field problem of a
    /// validation error ("Password: String should have at least 8 characters" becomes a readable sentence).
    var detail: String? {
        guard case .http(_, let body) = self,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return nil }
        if let text = json["detail"] as? String { return text }
        if let first = (json["detail"] as? [[String: Any]])?.first {
            let field = ((first["loc"] as? [Any])?.last as? String)?.replacingOccurrences(of: "_", with: " ").capitalized
            switch first["type"] as? String {
            case "string_too_short" where field == "Password": return "Your password needs at least 8 characters."
            case "string_too_short": return "\(field ?? "A field") is too short."
            case "missing": return "\(field ?? "A field") is required."
            default: return field.map { "Please check \($0.lowercased())." }
            }
        }
        return nil
    }
}

/// Text for any error shown in the UI, including "no connection" cases.
func friendlyMessage(_ error: Error) -> String {
    if let urlError = error as? URLError {
        switch urlError.code {
        case .notConnectedToInternet, .cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .timedOut,
             .dnsLookupFailed, .internationalRoamingOff:
            return "Can't reach the server. Check your connection and that you're on the same Wi-Fi as the backend."
        default: return "Network problem. Please try again."
        }
    }
    return error.localizedDescription
}

private struct AnyEncodable: Encodable {
    let value: Encodable
    init(_ value: Encodable) { self.value = value }
    func encode(to encoder: Encoder) throws { try value.encode(to: encoder) }
}

extension JSONDecoder.DateDecodingStrategy {
    static var iso8601WithFractionalFallback: JSONDecoder.DateDecodingStrategy {
        .custom { decoder in
            let s = try decoder.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = f.date(from: s) { return d }
            f.formatOptions = [.withInternetDateTime]
            if let d = f.date(from: s) { return d }
            // Backend may emit naive timestamps without a timezone.
            let n = DateFormatter()
            n.locale = Locale(identifier: "en_US_POSIX")
            n.timeZone = TimeZone(identifier: "UTC")
            for fmt in ["yyyy-MM-dd'T'HH:mm:ss.SSSSSS", "yyyy-MM-dd'T'HH:mm:ss"] {
                n.dateFormat = fmt
                if let d = n.date(from: s) { return d }
            }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad date \(s)"))
        }
    }
}
