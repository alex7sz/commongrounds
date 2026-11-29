import XCTest
@testable import CommonGrounds

/// A planned event whose time has passed is only for the people who took part, until the organizer posts it.
final class PastEventVisibilityTests: XCTestCase {
    private func event(date: Date, status: EventStatus = .upcoming, exchange: ExchangeKind? = nil) -> Event {
        var e = Event(id: "e1", title: "Game night", details: "", communityID: "c1", organizerID: "org", date: date,
                      place: "Café", latitude: 48.1, longitude: 11.6, type: .social, attendeeIDs: ["org", "member"], chatID: "chat")
        e.status = status
        e.exchange = exchange
        return e
    }

    func testAPlannedEventInThePastIsPastDue() {
        XCTAssertTrue(event(date: Date().addingTimeInterval(-3600)).isPastDue)
    }

    func testAnEventInTheFutureIsNotPastDue() {
        XCTAssertFalse(event(date: Date().addingTimeInterval(3600)).isPastDue)
    }

    func testACompletedEventIsNotPastDue() {
        XCTAssertFalse(event(date: Date().addingTimeInterval(-3600), status: .completed).isPastDue)
    }

    func testARequestOrOfferIsNeverPastDue() {
        XCTAssertFalse(event(date: Date().addingTimeInterval(-3600), exchange: .need).isPastDue)
    }

    func testOnlyTheOrganizerAndTheMembersSeeAPastDueEvent() {
        let e = event(date: Date().addingTimeInterval(-3600))
        XCTAssertTrue(e.isVisible(to: "org"))
        XCTAssertTrue(e.isVisible(to: "member"))
        XCTAssertFalse(e.isVisible(to: "stranger"))
    }

    func testEveryoneSeesAnEventThatIsStillComing() {
        XCTAssertTrue(event(date: Date().addingTimeInterval(3600)).isVisible(to: "stranger"))
    }
}
