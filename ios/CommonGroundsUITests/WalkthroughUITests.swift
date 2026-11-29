import XCTest

/// Walks through the app like a neighbor would (local backend, `-devLogin Anna`) and saves a screenshot of every step.
/// Run by hand: `xcodebuild test -scheme CommonGrounds -destination id=<simulator> -only-testing:CommonGroundsUITests/WalkthroughUITests`
final class WalkthroughUITests: XCTestCase {
    private let dir = "/private/tmp/claude-501/-Users-juliaraithel-Desktop-juliashackatumproject/ffce5a39-641c-475e-a700-8cd287ccb1e2/scratchpad/walk"
    private var app: XCUIApplication!
    private var n = 0

    override func setUp() {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        app = XCUIApplication()
        app.launchArguments = ["-devLogin", "Anna"]
        app.launch()
        _ = app.buttons["Feed"].waitForExistence(timeout: 20)
        sleep(3)
    }

    private func shot(_ name: String) {
        n += 1
        let s = XCUIScreen.main.screenshot()
        try? s.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(String(format: "%02d-%@.png", n, name)))
        add(XCTAttachment(screenshot: s))
    }

    @discardableResult private func tap(_ e: XCUIElement, wait: TimeInterval = 4) -> Bool {
        guard e.waitForExistence(timeout: wait) else { return false }
        e.tap(); sleep(1); return true
    }
    private func back() {
        let b = app.navigationBars.buttons.firstMatch
        if b.exists { b.tap() } else { app.swipeRight() }
        sleep(1)
    }
    private func tab(_ name: String) {
        let all = app.buttons.matching(identifier: name).allElementsBoundByIndex
        if let b = all.last { b.tap(); sleep(2) }
    }
    /// Taps outside of an open menu or pop-over (the status bar area, where nothing sits).
    private func dismissMenu() { app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.02)).tap(); sleep(1) }

    func testFeed() {
        shot("feed")
        app.swipeUp(); sleep(1); shot("feed-scrolled")
        app.swipeDown(); app.swipeDown()
        // open the first post card
        let firstCard = app.scrollViews.firstMatch.otherElements.firstMatch
        _ = firstCard
        app.scrollViews.firstMatch.swipeDown()
        // tap on the first title
        let cards = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'clean-up' OR label CONTAINS 'Run around'"))
        if tap(cards.firstMatch) { shot("feed-post-detail"); back() }
        // reaction
        let party = app.buttons.matching(NSPredicate(format: "label CONTAINS '🎉'")).firstMatch
        if tap(party) { shot("feed-reaction") }
        // post news
        if tap(app.buttons["Post news"]) { shot("feed-post-news-menu"); dismissMenu() }
    }

    func testEvents() {
        tab("Events"); shot("events-all")
        for s in ["I'm going", "I'm planning"] { if tap(app.buttons[s]) { shot("events-" + s.replacingOccurrences(of: "'", with: "")) } }
        tap(app.buttons["All"]); sleep(1)
        let cards = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Join' OR label CONTAINS 'Going'"))
        _ = cards
        // open the first event card
        let first = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Sunday hike' OR label CONTAINS 'Bike repair' OR label CONTAINS 'Clean-up'")).firstMatch
        if tap(first) { shot("event-detail"); app.swipeUp(); sleep(1); shot("event-detail-bottom"); back() }
        // join / leave
        let join = app.buttons["Join"].firstMatch
        if tap(join) { shot("event-joined") ; tap(app.buttons["Going ✓"].firstMatch); shot("event-left") }
        // filter
        let filter = app.buttons.matching(NSPredicate(format: "label CONTAINS 'ilter'")).firstMatch
        if tap(filter) { shot("events-filter"); dismissMenu() }
        // create
        if tap(app.buttons["New event"]) { shot("event-create"); app.swipeUp(); shot("event-create-bottom"); back() }
    }

    func testExchange() {
        tab("Exchange"); shot("exchange-all")
        for s in ["I'm helping", "I'm seeking"] { if tap(app.buttons[s]) { shot("exchange-" + s.replacingOccurrences(of: "'", with: "")) } }
        tap(app.buttons["All"])
        app.swipeUp(); shot("exchange-scrolled"); app.swipeDown()
        let card = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Food' OR label CONTAINS 'bike' OR label CONTAINS 'Kids'")).firstMatch
        if tap(card) { shot("exchange-detail"); back() }
        if tap(app.buttons["Create"]) { shot("exchange-create-menu") ; if tap(app.buttons["Ask for something"]) { shot("request-create"); app.swipeUp(); shot("request-create-bottom"); back() } }
        if tap(app.buttons["Create"]) { if tap(app.buttons["Offer something"]) { shot("offer-create"); app.swipeUp(); shot("offer-create-bottom"); back() } }
    }

    func testChatsAndProfile() {
        tab("Chats"); shot("chats")
        let row = app.cells.firstMatch
        if tap(row) { shot("chat-open"); back() }
        tab("Feed")
        let avatar = app.buttons.matching(NSPredicate(format: "label CONTAINS 'rofile'")).firstMatch
        if tap(avatar) { shot("profile") ; app.swipeUp(); shot("profile-bottom") }
    }
}
