import Foundation

enum AppConfig {
    /// Backend URL. Set `API_BASE_URL` in Config/Base.xcconfig (override in Config/Local.xcconfig for a real iPhone).
    static let baseURL: URL = {
        let configured = Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String
        return configured.flatMap(URL.init(string:)) ?? URL(string: "http://localhost:8000")!
    }()

    /// Placeholder search origin until device location is wired up (central Munich).
    static let defaultLocation = (lat: 48.1374, lon: 11.5755)
    static let nearbyMaxKm = 10
}
