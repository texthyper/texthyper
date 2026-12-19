import XCTest

/// Scrolls an article in a 7,000-article library (`--fixtures large`) while
/// the app syncs, with the stall monitor on (`--hitches`). The numbers go to
/// the log, not the test result:
///
///     xcrun simctl spawn booted log stream --predicate 'category == "hitches"'
///
/// `testScrollDuringFirstSync` starts from an empty store; run
/// `testScrollAfterSync` after it for a library that's already in.
@MainActor
final class PerformanceUITests: XCTestCase {
    func testScrollDuringFirstSync() {
        scrollArticle(launchArguments: ["--fixtures", "large", "--reset", "--hitches"])
    }

    func testScrollAfterSync() {
        scrollArticle(launchArguments: ["--fixtures", "large", "--hitches"])
    }

    private func scrollArticle(launchArguments: [String]) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = launchArguments + ["-reader.selectionIntroSeen", "YES"]
        app.launch()

        let row = app.staticTexts["Walking 1"]
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        row.tap()
        let webView = app.webViews.firstMatch
        XCTAssertTrue(webView.waitForExistence(timeout: 20))
        XCTAssertTrue(webView.staticTexts.firstMatch.waitForExistence(timeout: 20))

        let end = Date().addingTimeInterval(40)
        while Date() < end {
            for _ in 0 ..< 3 {
                webView.swipeUp(velocity: .default)
            }
            webView.swipeDown(velocity: .default)
        }
    }
}
