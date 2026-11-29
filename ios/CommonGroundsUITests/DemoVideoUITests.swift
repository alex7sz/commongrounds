import XCTest

/// A scripted tour of the app for the demo video (mock data, no backend). Not a test of behaviour:
/// it only has to get through. A shell script records the simulator while it runs, see `READY` / `DONE`.
final class DemoVideoUITests: XCTestCase {
    private let dir = "/private/tmp/claude-501/-Users-juliaraithel-Desktop-juliashackatumproject/ffce5a39-641c-475e-a700-8cd287ccb1e2/scratchpad/demo"
    private var app: XCUIApplication!
    private var n = 0

    private func mark(_ name: String) { try? Data().write(to: URL(fileURLWithPath: dir).appendingPathComponent(name)) }
    private func pause(_ s: Double) { Thread.sleep(forTimeInterval: s) }
    private func look(_ name: String) {
        n += 1
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(String(format: "step-%02d-%@.png", n, name)))
    }
    @discardableResult private func tap(_ e: XCUIElement, wait: TimeInterval = 5, after: Double = 1.2) -> Bool {
        guard e.waitForExistence(timeout: wait) else { XCTFail("missing: \(e)"); return false }
        e.tap(); pause(after); return true
    }
    private func tab(_ name: String) {
        // the Chats tab carries the unread count in its name
        let q = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name))
        if q.count == 0 { try? app.debugDescription.write(toFile: dir + "/hierarchy.txt", atomically: true, encoding: .utf8) }
        tap(q.allElementsBoundByIndex.last ?? q.firstMatch, after: 1.8)
    }
    private func slowScroll(_ times: Int = 1) { for _ in 0..<times { app.swipeUp(velocity: .slow); pause(1.0) } }
    private func back() {
        let bar = app.navigationBars.buttons.firstMatch
        if bar.exists && bar.isHittable { bar.tap() }
        else if app.buttons["Back"].exists { app.buttons["Back"].tap() }
        else { // swipe in from the left edge
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5)).press(forDuration: 0.1,
                thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        }
        pause(1.4)
    }

    func testDemo() {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for f in ["READY", "DONE"] { try? FileManager.default.removeItem(atPath: dir + "/" + f) }
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-mockSession", "YES", "-forceOnboarding", "YES"]
        app.launch()
        XCTAssertTrue(app.staticTexts["What are you into?"].waitForExistence(timeout: 20))
        pause(2)
        mark("READY")
        pause(2.5)

        // 1. Sign-up: pick interests
        for t in ["Cycling", "Gardening", "Clean-ups & nature", "Cooking & baking"] { tap(app.buttons[t], after: 0.9) }
        look("interests"); pause(1.5)
        tap(app.buttons["Continue"], after: 2)
        // location: pick the city
        tap(app.buttons["Munich"].firstMatch, after: 2.5)
        look("location"); tap(app.buttons["Continue"], after: 2.5)
        // communities, with the recommendations
        pause(3.5); look("communities")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Join'")).firstMatch, after: 3)

        // 2. Feed
        pause(2); look("feed"); slowScroll(2); app.swipeDown(velocity: .fast); pause(0.8); app.swipeDown(velocity: .fast); pause(1)
        tap(app.staticTexts["Isar riverbank clean-up"].firstMatch, after: 2)
        app.swipeLeft(); pause(1.4); app.swipeLeft(); pause(1.4); look("news")
        slowScroll(1); back()

        // 3. Events: one that fits the interests
        tab("Events"); pause(1.5); look("events")
        tap(app.staticTexts["Critical Mass Ride"].firstMatch, after: 2.5)
        look("event-detail"); tap(app.buttons["Join"].firstMatch, after: 2.2)
        look("event-joined"); back()

        // 4. Find and join a community: Freimann, where much of the neighborhood is happening
        tap(app.buttons["Find communities"], after: 2.5)
        look("finder"); pause(1.5)
        let search = app.textFields["Search places, clubs, groups"]
        if tap(search, after: 0.8) { search.typeText("Freimann\n"); pause(2) }
        tap(app.buttons["Join"].firstMatch, after: 2.2)
        tap(app.buttons["Join"].firstMatch, after: 2.5); look("joined")
        if let x = app.buttons.matching(identifier: "Close").allElementsBoundByIndex.first(where: { $0.isHittable }) { x.tap(); pause(1.8) }

        // 5. Exchange with recommendations
        tab("Exchange"); pause(2.5); look("exchange"); slowScroll(2); app.swipeDown(velocity: .fast); pause(0.8)
        tap(app.staticTexts["Bike mechanics for the repair workshop"].firstMatch, after: 2.5)
        look("request"); slowScroll(1); back()

        // 6. Messages
        tab("Chats"); pause(1.8); look("chats")
        tap(app.staticTexts["Tomatoes & fresh herbs"].firstMatch, after: 2.2)
        let field = app.textFields["Message"]
        if tap(field, after: 1) { field.typeText("Hi! Can I pick up some tomatoes on Saturday?\n"); pause(2.5); look("chat") }
        back(); pause(1)

        // 7. Profile
        // the picture in the top right corner has no name, so it is tapped by its place
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.915, dy: 0.087)).tap(); pause(2.5)
        look("profile"); slowScroll(1); pause(1.5)
        mark("DONE")
    }
}
