import Foundation

@MainActor
final class LiveChatSocket {
    var onMessage: ((APIMessage) -> Void)?
    var onTyping: ((String, Bool) -> Void)?
    var onStateChange: ((Bool) -> Void)?

    private let url: URL
    private let session: URLSession
    private var task: URLSessionWebSocketTask?
    private var reconnectTask: Task<Void, Never>?
    private var stopped = false
    private var retry = 0

    init(url: URL, session: URLSession = .shared) {
        self.url = url
        self.session = session
    }

    func start() {
        stopped = false
        reconnectTask?.cancel()
        open()
    }

    func stop() {
        stopped = true
        reconnectTask?.cancel()
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        onStateChange?(false)
    }

    func sendTyping(_ isTyping: Bool) {
        guard let task else { return }
        Task { try? await task.send(.string("{\"type\":\"typing\",\"is_typing\":\(isTyping ? "true" : "false")}")) }
    }

    private func open() {
        guard !stopped else { return }
        task?.cancel(with: .goingAway, reason: nil)
        let next = session.webSocketTask(with: url)
        task = next
        next.resume()
        retry = 0
        onStateChange?(true)
        receive(on: next)
    }

    private func receive(on socket: URLSessionWebSocketTask) {
        socket.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.task === socket, !self.stopped else { return }
                switch result {
                case .success(.string(let text)):
                    self.handle(text)
                    self.receive(on: socket)
                case .success:
                    self.receive(on: socket)
                case .failure:
                    self.scheduleReconnect()
                }
            }
        }
    }

    private func handle(_ text: String) {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = object["type"] as? String else { return }
        if type == "message", let messageData = try? JSONSerialization.data(withJSONObject: object["message"] as Any),
           let message = try? Self.decoder.decode(APIMessage.self, from: messageData) {
            onMessage?(message)
        } else if type == "typing", let userID = object["user_id"] as? String {
            onTyping?(userID, object["is_typing"] as? Bool ?? false)
        }
    }

    private func scheduleReconnect() {
        guard !stopped else { return }
        task = nil
        onStateChange?(false)
        let delay = min(pow(2.0, Double(retry)), 30.0)
        retry += 1
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.open()
        }
    }

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601WithFractionalFallback
        return decoder
    }()
}
