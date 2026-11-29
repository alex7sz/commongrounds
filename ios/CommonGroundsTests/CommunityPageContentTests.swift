import XCTest
@testable import CommonGrounds

/// The community page lists the next 3 events and the open requests and offers of that community.
@MainActor
final class CommunityPageContentTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func event(_ id: String, community: String = "c1", days: Double, posted: Bool = false) -> Event {
        var e = Event(id: id, title: id, details: "", communityID: community, organizerID: "org", date: now.addingTimeInterval(days * 86_400),
                      place: "Café", latitude: 48.1, longitude: 11.6, type: .social, attendeeIDs: ["org"], chatID: "chat-" + id)
        e.posted = posted
        return e
    }

    private func wanted(_ id: String, community: String, closed: Bool = false) -> WantedRequest {
        WantedRequest(id: id, title: id, details: "", category: .food, requesterID: "u", communityID: community,
                      when: "", helperIDs: [], needed: 3, chatID: "chat-" + id, closed: closed)
    }

    private func offer(_ id: String, community: String, given: Bool = false) -> OfferItem {
        var o = OfferItem(id: id, title: id, details: "", category: .food, ownerID: "u", communityID: community,
                          place: "", distance: "", postedAgo: "")
        if given { o.givenToID = "x" }
        return o
    }

    private func store() -> Store {
        let s = Store()
        s.events = []; s.wanted = []; s.offers = []
        return s
    }

    func testUpcomingEventsAreOnlyThisCommunitiesNext3SortedByDate() {
        let s = store()
        s.events = [event("e5", days: 5), event("e1", days: 1), event("other", community: "c2", days: 2),
                    event("e3", days: 3), event("e2", days: 2), event("past", days: -1)]
        XCTAssertEqual(s.pageContent(for: "c1", now: now).upcomingEvents.map(\.id), ["e1", "e2", "e3"])
    }

    func testPostedAndPastEventsAreExcluded() {
        let s = store()
        s.events = [event("posted", days: 1, posted: true), event("past", days: -2), event("ok", days: 2)]
        XCTAssertEqual(s.pageContent(for: "c1", now: now).upcomingEvents.map(\.id), ["ok"])
    }

    func testWantedAndOffersAreFilteredByCommunity() {
        let s = store()
        s.wanted = [wanted("w1", community: "c1"), wanted("w2", community: "c2"), wanted("w3", community: "c1", closed: true)]
        s.offers = [offer("o1", community: "c1"), offer("o2", community: "c2"), offer("o3", community: "c1", given: true)]
        let c = s.pageContent(for: "c1", now: now)
        XCTAssertEqual(c.wanted.map(\.id), ["w1"])
        XCTAssertEqual(c.offers.map(\.id), ["o1"])
    }

    func testEmptyCommunityGivesEmptyContent() {
        let s = store()
        s.events = [event("e1", days: 1)]
        let c = s.pageContent(for: "nowhere", now: now)
        XCTAssertTrue(c.upcomingEvents.isEmpty)
        XCTAssertTrue(c.wanted.isEmpty)
        XCTAssertTrue(c.offers.isEmpty)
    }
}
