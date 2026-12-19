import XCTest

/// The two-page layout, where the window is wide enough for it: an iPad in
/// landscape, or an iPhone Duo that is open (unfold the simulator first, see
/// the README). Opens an article, turns pages with a swipe and with taps on
/// the page edges, brings the bars back with a tap on the middle, then goes
/// back to one column from Text Settings.
final class TwoPagesUITests: XCTestCase {
    /// A double tap on a paragraph highlights it on two pages too.
    func testDoubleTapHighlightsAParagraph() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--fixtures", "--reset", "-reader.twoPages", "YES", "-reader.pageTurns", "YES", "-reader.selectionIntroSeen", "YES"]
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        app.launch()
        defer { XCUIDevice.shared.orientation = .portrait }

        let title = app.staticTexts["The Energies of Men"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        let window = app.windows.firstMatch.frame
        try XCTSkipUnless(window.width >= 700 && window.width > window.height, "no room for two pages on this screen")
        title.tap()

        let webView = app.webViews.firstMatch
        let opening = webView.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Though it would seem")).firstMatch
        XCTAssertTrue(opening.waitForExistence(timeout: 10))
        pause()
        // Inward: the outer quarter of the pages turns them.
        opening.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).doubleTap()
        XCTAssertTrue(app.descendants(matching: .any)["highlight-toolbar"].firstMatch.waitForExistence(timeout: 5), "the paragraph's toolbar opens")
        XCTAssertTrue(opening.isHittable, "no page turned")
        snapshot(app, "double-tap-two-pages")
    }

    func testTurningPages() throws {
        let app = XCUIApplication()
        // On an iPad two pages are off until asked for.
        app.launchArguments = ["--fixtures", "--reset", "-reader.twoPages", "YES", "-reader.pageTurns", "YES", "-reader.selectionIntroSeen", "YES"]
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        app.launch()
        defer { XCUIDevice.shared.orientation = .portrait }

        let title = app.staticTexts["The Energies of Men"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        let window = app.windows.firstMatch.frame
        try XCTSkipUnless(window.width >= 700 && window.width > window.height, "no room for two pages on this screen")
        title.tap()

        let webView = app.webViews.firstMatch
        let opening = webView.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Though it would seem")).firstMatch
        XCTAssertTrue(opening.waitForExistence(timeout: 10))
        pause()
        snapshot(app, "first-pages")
        // The list has stepped aside: the pages have the window.
        XCTAssertGreaterThan(webView.frame.width, window.width * 0.85)
        // So have the bars, until a tap on the middle of the pages.
        XCTAssertFalse(app.buttons["Text Settings"].firstMatch.exists)
        // Two columns: the article's opening is on the left page only.
        XCTAssertLessThan(opening.frame.maxX, webView.frame.midX)
        XCTAssertTrue(opening.isHittable)

        webView.swipeLeft()
        pause()
        snapshot(app, "second-pages")
        XCTAssertFalse(opening.isHittable, "a swipe turned the page")

        webView.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        pause()
        snapshot(app, "third-pages")
        webView.coordinate(withNormalizedOffset: CGVector(dx: 0.07, dy: 0.5)).tap()
        webView.swipeRight()
        pause()
        XCTAssertTrue(opening.isHittable, "back on the first pages")

        webView.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Text Settings"].firstMatch.waitForExistence(timeout: 5))
        pause()
        snapshot(app, "bars")
        app.buttons["Text Settings"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Text Settings"].waitForExistence(timeout: 5))
        app.collectionViews.firstMatch.swipeUp()
        let twoPages = app.switches["Two Pages"].firstMatch
        XCTAssertTrue(twoPages.waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches["Page Turn Animation"].firstMatch.exists)
        pause()
        snapshot(app, "text-settings")
        twoPages.switches.firstMatch.tap()
        XCTAssertTrue(app.switches["Page Turn Animation"].firstMatch.waitForNonExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.9)).tap()
        pause()
        snapshot(app, "one-column")
        // One column again, in the middle of the window.
        XCTAssertGreaterThan(opening.frame.maxX, webView.frame.midX)
    }

    /// `TEST_RUNNER_TH_PAUSE=<seconds>` holds each screen for
    /// `xcrun simctl io <device> screenshot` from outside (see LayoutUITests).
    private func pause() {
        let seconds = UInt32(ProcessInfo.processInfo.environment["TH_PAUSE"] ?? "") ?? 1
        sleep(seconds)
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
