import Foundation
import Observation
import Security

/// Seam so tests can avoid the real Keychain.
protocol TokenStorage {
    func load() -> String?
    func save(_ token: String)
    func clear()
}

struct KeychainTokenStorage: TokenStorage {
    private let service = "com.szuminska.commonground.auth"
    private let account = "access_token"

    private var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    func load() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func save(_ token: String) {
        clear()
        var query = baseQuery
        query[kSecValueData as String] = Data(token.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(query as CFDictionary, nil)
    }

    func clear() {
        SecItemDelete(baseQuery as CFDictionary)
    }
}

private struct AppleSignInRequest: Encodable {
    let identityToken: String
    let name: String?
}

private struct DevSignInRequest: Encodable {
    let name: String
}

private struct EmailAuthRequest: Encodable {
    let email: String
    let password: String
}

private struct EmailRegisterRequest: Encodable {
    let email: String
    let password: String
    let name: String
}

private struct CharityRegisterRequest: Encodable {
    let email: String
    let password: String
    let name: String
    let legalName: String
    let websiteURL: String
    let donationURL: String
    let city: String
    let demoVerify: Bool
}

private struct AuthResponse: Decodable {
    let accessToken: String
    let userId: String
}

/// Answer of the register endpoints: a session, or "confirm your email first" (no session yet).
private struct RegisterResponse: Decodable {
    let accessToken: String?
    let verificationRequired: Bool?
}

enum RegistrationResult { case signedIn, needsEmailConfirmation }

@Observable
final class AuthStore {
    private(set) var accessToken: String?
    var isLoggedIn: Bool { accessToken != nil }

    @ObservationIgnored private let storage: TokenStorage
    @ObservationIgnored private let baseURL: URL
    @ObservationIgnored private let session: URLSession

    init(baseURL: URL = AppConfig.baseURL,
         storage: TokenStorage = KeychainTokenStorage(),
         session: URLSession = .shared) {
        self.baseURL = baseURL
        self.storage = storage
        self.session = session
        self.accessToken = storage.load()
    }

    /// Authenticated API client; reads the current token on every request.
    var api: APIClient {
        APIClient(baseURL: baseURL, tokenProvider: { [weak self] in self?.accessToken }, session: session)
    }

    func signIn(identityToken: String, name: String?) async throws {
        let unauthenticated = APIClient(baseURL: baseURL, tokenProvider: { nil }, session: session)
        let response: AuthResponse = try await unauthenticated.request(
            "/auth/apple", method: "POST",
            body: AppleSignInRequest(identityToken: identityToken, name: name))
        storage.save(response.accessToken)
        accessToken = response.accessToken
    }

    func signIn(email: String, password: String) async throws {
        let unauthenticated = APIClient(baseURL: baseURL, tokenProvider: { nil }, session: session)
        let response: AuthResponse = try await unauthenticated.request(
            "/auth/email/login", method: "POST",
            body: EmailAuthRequest(email: email, password: password))
        storage.save(response.accessToken)
        accessToken = response.accessToken
    }

    func register(name: String, email: String, password: String) async throws -> RegistrationResult {
        let unauthenticated = APIClient(baseURL: baseURL, tokenProvider: { nil }, session: session)
        let response: RegisterResponse = try await unauthenticated.request(
            "/auth/email/register", method: "POST",
            body: EmailRegisterRequest(email: email, password: password, name: name))
        return startSession(response)
    }

    private func startSession(_ response: RegisterResponse) -> RegistrationResult {
        guard let token = response.accessToken else { return .needsEmailConfirmation }
        storage.save(token)
        accessToken = token
        return .signedIn
    }

    func registerCharity(name: String, email: String, password: String, legalName: String,
                         websiteURL: String, donationURL: String, city: String, demoVerify: Bool) async throws -> RegistrationResult {
        let unauthenticated = APIClient(baseURL: baseURL, tokenProvider: { nil }, session: session)
        let response: RegisterResponse = try await unauthenticated.request(
            "/auth/charity/register", method: "POST",
            body: CharityRegisterRequest(email: email, password: password, name: name,
                                         legalName: legalName, websiteURL: websiteURL,
                                         donationURL: donationURL, city: city, demoVerify: demoVerify))
        return startSession(response)
    }

    #if DEBUG
    /// Dev login without Apple (backend needs DEV_LOGIN=1, as the local compose stack has).
    /// Used when the app is launched with `-devLogin <name>`, e.g. by agents in the simulator.
    func devSignIn(name: String) async throws {
        let unauthenticated = APIClient(baseURL: baseURL, tokenProvider: { nil }, session: session)
        let response: AuthResponse = try await unauthenticated.request(
            "/auth/dev", method: "POST", body: DevSignInRequest(name: name))
        storage.save(response.accessToken)
        accessToken = response.accessToken
    }
    #endif

    func signOut() {
        storage.clear()
        accessToken = nil
    }
}
