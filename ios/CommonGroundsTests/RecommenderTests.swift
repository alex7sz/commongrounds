import XCTest
@testable import CommonGrounds

/// What the "For you" recommendations pick up, and what they must leave alone.
final class RecommenderTests: XCTestCase {
    func testCleanAsAnAdjectiveIsNotACleanUp() {
        // "Winter coats ... clean and in good shape" is about clothes, not about picking up litter
        let m = Recommender.matches(title: "Winter coats and warm boots Clothing", details: "Adult sizes, clean and in good shape.", interests: [.nature])
        XCTAssertEqual(m, [])
    }

    func testACleanUpInTheTitleMatches() {
        XCTAssertEqual(Recommender.matches(title: "Clean-up at the lake", interests: [.nature, .sport]), [.nature])
        XCTAssertEqual(Recommender.matches(title: "Lakeside cleanup", interests: [.nature]), [.nature])
    }

    func testOnePassingMentionInTheDescriptionIsNotEnough() {
        let m = Recommender.matches(title: "Visitors for the care home", details: "Residents love a chat, a walk in the garden or a game of cards.", interests: [.garden])
        XCTAssertEqual(m, [])
    }

    func testTwoDifferentKeywordsInTheDescriptionMatch() {
        let m = Recommender.matches(title: "Saturday morning", details: "We plant seeds and herbs together.", interests: [.garden])
        XCTAssertEqual(m, [.garden])
    }

    func testTheTitleOfARequestOrOfferMatches() {
        XCTAssertEqual(Recommender.matches(title: "Bike mechanics for the repair workshop", interests: [.cycling]), [.cycling])
        XCTAssertEqual(Recommender.matches(title: "Garden tool set", interests: [.garden]), [.garden])
        XCTAssertEqual(Recommender.matches(title: "Apples from my tree", interests: [.garden]), [.garden])
    }

    func testNothingPickedMeansNothingRecommended() {
        XCTAssertEqual(Recommender.matches(title: "Bike ride", interests: []), [])
    }

    func testMatchesKeepTheOrderOfTheInterests() {
        XCTAssertEqual(Recommender.matches(title: "Bike ride to the garden", interests: [.garden, .cycling]), [.garden, .cycling])
    }

    func testWholeWordKeywordsDoNotMatchInsideOtherWords() {
        // "read" must not find "ready", "park" must not find "parking"
        XCTAssertEqual(Recommender.matches(title: "Ready for parking", interests: [.books, .nature]), [])
    }
}
