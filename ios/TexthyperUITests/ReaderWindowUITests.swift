import XCTest

/// On an iPad the reader has the window when an article opens. The sidebar
/// button brings the list back, and from then on articles open with the list
/// beside them, until it is hidden again.
final class ReaderWindowUITests: XCTestCase {
    func testTheListStepsAsideAndIsRememberedOnceBroughtBack() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "an iPhone shows one screen at a time")
        let app = XCUIApplication()
        app.launchArguments = ["--fixtures", "--reset", "-reader.twoPages", "NO", "-reader.selectionIntroSeen", "YES"]
        app.launch()

        let first = app.staticTexts["The Energies of Men"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        let window = app.windows.firstMatch.frame
        first.tap()

        let webView = app.webViews.firstMatch
        XCTAssertTrue(webView.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Though it would seem")).firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        XCTAssertGreaterThan(webView.frame.width, window.width * 0.85, "the reader has the window")
        XCTAssertFalse(app.buttons["Hide List"].exists)

        app.buttons["Show Sidebar"].firstMatch.tap()
        let second = app.staticTexts["The Yosemite"].firstMatch
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Hide List"].waitForExistence(timeout: 5))
        sleep(1)
        XCTAssertLessThan(webView.frame.width, window.width * 0.85, "the list is beside the reader")

        second.tap()
        XCTAssertTrue(webView.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Mono Trail")).firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        XCTAssertTrue(app.buttons["Hide List"].exists, "the list stays once it was brought back")
        XCTAssertLessThan(webView.frame.width, window.width * 0.85)

        app.buttons["Hide List"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Hide List"].waitForNonExistence(timeout: 5))
        sleep(1)
        XCTAssertGreaterThan(webView.frame.width, window.width * 0.85, "hidden again")

        app.terminate()
        app.launchArguments = ["--fixtures", "-reader.twoPages", "NO", "-reader.selectionIntroSeen", "YES"]
        app.launch()
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        XCTAssertTrue(webView.waitForExistence(timeout: 10))
        sleep(2)
        XCTAssertGreaterThan(webView.frame.width, window.width * 0.85, "hidden is remembered")
    }

    /// Two pages take the window in landscape. Back in portrait, the list is
    /// where the reader left it.
    func testTheListComesBackAfterTwoPages() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "an iPhone shows one screen at a time")
        let app = XCUIApplication()
        app.launchArguments = ["--fixtures", "--reset", "-reader.twoPages", "YES", "-reader.selectionIntroSeen", "YES"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        defer { XCUIDevice.shared.orientation = .portrait }

        let title = app.staticTexts["The Energies of Men"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        let showSidebar = app.buttons["Show Sidebar"].firstMatch
        XCTAssertTrue(showSidebar.waitForExistence(timeout: 10))
        showSidebar.tap()
        let hideList = app.buttons["Hide List"].firstMatch
        XCTAssertTrue(hideList.waitForExistence(timeout: 5))

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(hideList.waitForNonExistence(timeout: 10), "two pages take the window")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(hideList.waitForExistence(timeout: 10), "the list is beside the reader again")
    }
}
