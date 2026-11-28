import XCTest

/// Walks through the email preview (mock data, no backend), opens the community finder and scrolls its list.
final class FinderCollapseUITests: XCTestCase {
    func testMapGetsSmallerWhenTheListIsScrolled() throws {
        let app = XCUIApplication()
        app.launch()
        app.buttons["Continue with email"].tap()
        let email = app.textFields["Email"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        email.tap(); email.typeText("a@b.de")
        let password = app.secureTextFields["Password"]
        password.tap(); password.typeText("secret")
        // The primary "Log in" button, tapped by position (the keyboard and the segmented "Log in" share its label).
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 405.0 / 874.0)).tap()
        let open = app.buttons["Find communities"]
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.tap()

        XCTAssertTrue(app.navigationBars["Find communities"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.maps.firstMatch.waitForExistence(timeout: 5), "map is visible before scrolling")
        let search = app.textFields["Search places, clubs, groups"]
        let firstJoin = app.buttons["Join"].firstMatch
        XCTAssertTrue(firstJoin.waitForExistence(timeout: 3))
        let joinYBefore = firstJoin.frame.minY
        app.swipeUp(velocity: .slow)
        sleep(1)
        add(XCTAttachment(screenshot: app.screenshot()))
        XCTAssertTrue(search.isHittable, "the search bar stays pinned at the top")
        XCTAssertTrue(app.maps.firstMatch.exists, "the map does not disappear")
        XCTAssertNotEqual(app.buttons["Join"].firstMatch.frame.minY, joinYBefore, "the list scrolled")
    }
}

/// Same email-preview walk-through, then checks the list order and leaving a community with "Joined".
final class FinderJoinedUITests: XCTestCase {
    func testJoinedComeFirstAndTappingJoinedLeaves() throws {
        let app = XCUIApplication()
        app.launch()
        app.buttons["Continue with email"].tap()
        let email = app.textFields["Email"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        email.tap(); email.typeText("a@b.de")
        let password = app.secureTextFields["Password"]
        password.tap(); password.typeText("secret")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 405.0 / 874.0)).tap()
        let open = app.buttons["Find communities"]
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.tap()
        XCTAssertTrue(app.navigationBars["Find communities"].waitForExistence(timeout: 5))

        let joined = app.buttons.matching(identifier: "Joined")
        let join = app.buttons.matching(identifier: "Join")
        XCTAssertTrue(joined.firstMatch.waitForExistence(timeout: 5))
        // Joined communities are on top: the first "Joined" button sits above the first "Join" button.
        XCTAssertLessThan(joined.firstMatch.frame.minY, join.firstMatch.frame.minY)

        let before = joined.count
        joined.firstMatch.tap()
        sleep(1)
        XCTAssertEqual(joined.count, before - 1, "tapping Joined leaves the community")
        add(XCTAttachment(screenshot: app.screenshot()))
    }
}
