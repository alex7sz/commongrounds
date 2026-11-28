import XCTest
@testable import CommonGrounds

final class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var lastRequest: URLRequest?
    nonisolated(unsafe) static var responseBody = Data("{\"ok\":true}".utf8)

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        StubURLProtocol.lastRequest = request
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: StubURLProtocol.responseBody)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

private struct Ok: Decodable { let ok: Bool }

final class APIClientTests: XCTestCase {
    private func makeClient(token: String?) -> APIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        StubURLProtocol.lastRequest = nil
        return APIClient(baseURL: URL(string: "http://test.local")!,
                         tokenProvider: { token },
                         session: URLSession(configuration: config))
    }

    func testAddsBearerTokenWhenProvided() async throws {
        let client = makeClient(token: "abc")
        let _: Ok = try await client.request("/me", method: "GET", body: nil)
        XCTAssertEqual(StubURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization"), "Bearer abc")
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.absoluteString, "http://test.local/me")
    }

    func testNoAuthHeaderWithoutToken() async throws {
        let client = makeClient(token: nil)
        let _: Ok = try await client.request("/auth/apple", method: "POST", body: nil)
        XCTAssertNil(StubURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization"))
    }
}
