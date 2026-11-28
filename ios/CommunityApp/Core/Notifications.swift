import Foundation
import Observation
import UIKit
import UserNotifications

@MainActor
@Observable
final class NotificationSettings {
    /// One instance for the whole app: the APNs token arrives asynchronously, after login.
    static let shared = NotificationSettings()

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var currentAPI: APIClient?
    @ObservationIgnored private var tokenObserver: NSObjectProtocol?

    private init() {
        tokenObserver = NotificationCenter.default.addObserver(forName: .apnsTokenRegistered, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.uploadSavedToken() }
        }
    }

    var chatNotificationsEnabled: Bool {
        get { access(keyPath: \.chatNotificationsEnabled); return defaults.object(forKey: "chatNotificationsEnabled") as? Bool ?? true }
        set { withMutation(keyPath: \.chatNotificationsEnabled) { defaults.set(newValue, forKey: "chatNotificationsEnabled") } }
    }

    private var savedToken: String? { defaults.string(forKey: "apnsDeviceToken") }

    /// Called after login (live mode): asks for permission the first time and registers this device.
    func start(api: APIClient) {
        currentAPI = api
        guard chatNotificationsEnabled else { return }
        uploadSavedToken()
        Task { await requestChatPermission() }
    }

    func setChatNotificationsEnabled(_ enabled: Bool) {
        chatNotificationsEnabled = enabled
        if enabled {
            uploadSavedToken()
            Task { await requestChatPermission() }
        } else if let api = currentAPI, let token = savedToken {
            Task { try? await api.send("/notifications/device-token", method: "DELETE", body: DeviceTokenBody(token: token)) }
        }
    }

    /// Asks iOS for permission (once) and, if allowed, requests an APNs token; the delegate stores it.
    func requestChatPermission() async {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
            if granted { UIApplication.shared.registerForRemoteNotifications() }
        } catch { }
    }

    private func uploadSavedToken() {
        guard chatNotificationsEnabled, let api = currentAPI, let token = savedToken else { return }
        Task { try? await api.send("/notifications/device-token", method: "POST", body: DeviceTokenBody(token: token)) }
    }
}

final class PushNotificationDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        UserDefaults.standard.set(deviceToken.map { String(format: "%02x", $0) }.joined(), forKey: "apnsDeviceToken")
        NotificationCenter.default.post(name: .apnsTokenRegistered, object: nil)
    }
}

extension Notification.Name {
    static let apnsTokenRegistered = Notification.Name("CommonGround.apnsTokenRegistered")
}
