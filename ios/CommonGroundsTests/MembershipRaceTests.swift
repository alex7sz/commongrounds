import XCTest
@testable import CommonGrounds

/// A tiny fake backend. `/me/communities` answers with the membership at the moment the request arrives,
/// but can deliver the answer late, like a slow refresh that was already running.
final class RaceStub: URLProtocol {
    nonisolated(unsafe) static var isMember = true
    nonisolated(unsafe) static var delayNextMine: TimeInterval = 0
    nonisolated(unsafe) static var role = "member"
    nonisolated(unsafe) static var leaveStatus = 204

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    private static let community = #"{"id":"c1","name":"Obergiesing","description":null,"kind":"neighborhood","slug":null,"lat":48.11,"lon":11.59,"radius_m":1500,"boundary":null,"member_count":3,"is_member":MEMBER,"role":"ROLE","chat_id":null,"posted_event_count":0,"impact":[],"distance_km":1.0}"#

    override func startLoading() {
        let path = request.url!.path
        var status = 200
        var body = "[]"
        var delay: TimeInterval = 0
        switch path {
        case "/me": body = #"{"id":"u1","name":"Ada"}"#
        case "/me/communities":
            body = Self.isMember ? "[" + Self.community.replacingOccurrences(of: "MEMBER", with: "true").replacingOccurrences(of: "ROLE", with: Self.role) + "]" : "[]"
            delay = Self.delayNextMine; Self.delayNextMine = 0
        case "/communities/nearby":
            body = "[" + Self.community.replacingOccurrences(of: "MEMBER", with: Self.isMember ? "true" : "false").replacingOccurrences(of: "ROLE", with: Self.role) + "]"
        case "/communities/c1/leave":
            status = Self.leaveStatus; body = status == 204 ? "" : #"{"detail":"You are the only admin."}"#
            if status == 204 { Self.isMember = false }
        case "/communities/c1/join": Self.isMember = true; status = 204; body = ""
        default: break
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        let data = Data(body.utf8)
        DispatchQueue.global().asyncAfter(deadline: .now() + delay) { [self] in
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() {}
}

@MainActor
final class MembershipRaceTests: XCTestCase {
    private func makeStore() -> Store {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RaceStub.self]
        let store = Store()
        store.api = APIClient(baseURL: URL(string: "http://test.local")!, tokenProvider: { "t" }, session: URLSession(configuration: config))
        return store
    }

    func testLeavingIsNotUndoneByARefreshThatWasAlreadyRunning() async throws {
        RaceStub.isMember = true; RaceStub.role = "member"; RaceStub.leaveStatus = 204
        let store = makeStore()
        await store.refresh()
        XCTAssertTrue(store.isJoined("c1"))

        RaceStub.delayNextMine = 0.5                  // a refresh starts now and answers late, still saying "member"
        let stale = Task { await store.refresh() }
        try await Task.sleep(for: .milliseconds(100))
        store.toggleCommunity("c1")                   // the user taps "Joined"
        XCTAssertFalse(store.isJoined("c1"), "the row changes right away")

        await stale.value                             // the late, outdated answer arrives
        XCTAssertFalse(store.isJoined("c1"), "the outdated answer must not put the community back")
        try await Task.sleep(for: .seconds(1))        // leave finished and a fresh refresh has run
        XCTAssertFalse(store.isJoined("c1"))
        XCTAssertFalse(RaceStub.isMember)
    }

    func testJoiningIsNotUndoneEither() async throws {
        RaceStub.isMember = false; RaceStub.role = "member"; RaceStub.leaveStatus = 204
        let store = makeStore()
        await store.refresh()
        XCTAssertFalse(store.isJoined("c1"))

        RaceStub.delayNextMine = 0.5
        let stale = Task { await store.refresh() }
        try await Task.sleep(for: .milliseconds(100))
        store.toggleCommunity("c1")
        XCTAssertTrue(store.isJoined("c1"))
        await stale.value
        XCTAssertTrue(store.isJoined("c1"))
        try await Task.sleep(for: .seconds(1))
        XCTAssertTrue(store.isJoined("c1"))
    }

    func testTheOnlyAdminStaysPutAndGetsAnExplanation() async throws {
        RaceStub.isMember = true; RaceStub.role = "admin"; RaceStub.leaveStatus = 409
        let store = makeStore()
        await store.refresh()
        XCTAssertTrue(store.community("c1")?.isAdmin == true)

        store.toggleCommunity("c1")
        XCTAssertTrue(store.isJoined("c1"), "an admin's row doesn't move before the server agrees")
        try await Task.sleep(for: .seconds(1))
        XCTAssertTrue(store.isJoined("c1"), "still a member: the server refused")
        XCTAssertEqual(store.leaveBlockedID, "c1", "the finder is told to explain why")
    }
}
