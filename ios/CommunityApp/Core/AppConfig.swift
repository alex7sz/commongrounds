import Foundation

enum AppConfig {
    /// Single place to change the backend URL.
    static let baseURL = URL(string: "http://localhost:8000")!

    /// Placeholder search origin until device location is wired up (central Munich).
    static let defaultLocation = (lat: 48.1374, lon: 11.5755)
    static let nearbyMaxKm = 10
}
