import XCTest

/// Screenshots of the main screens in both orientations, for checking the
/// layout on a given simulator (iPad mini is the closest stand-in for the
/// iPhone Duo's inner display until Xcode 27.1 is installed).
final class LayoutUITests: XCTestCase {
    func testScreensInBothOrientations() {
        continueAfterFailure = true
        let app = XCUIApplication()
        // One column, also on an open iPhone Duo: two pages are TwoPagesUITests'.
        app.launchArguments = ["--fixtures", "--reset", "-reader.twoPages", "NO", "-reader.selectionIntroSeen", "YES"]
        app.launch()

        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            let name = orientation == .portrait ? "portrait" : "landscape"
            sleep(1)

            // Compact, second round: the reader is still open (and its own
            // heading carries the title); go back to the list.
            let back = app.buttons["BackButton"].firstMatch
            if app.webViews.firstMatch.exists, back.exists { back.tap() }
            let title = app.staticTexts["The Energies of Men"].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            pause()
            snapshot(app, "\(name)-list")

            title.tap()
            let webView = app.webViews.firstMatch
            XCTAssertTrue(webView.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Though it would seem")).firstMatch.waitForExistence(timeout: 10))
            pause()
            snapshot(app, "\(name)-reader")

            app.buttons["Highlights"].firstMatch.tap()
            XCTAssertTrue(app.navigationBars["0 Highlights"].waitForExistence(timeout: 5), "highlights panel opened (\(name))")
            pause()
            snapshot(app, "\(name)-highlights")
            if app.buttons["Done"].exists {
                // Compact: a sheet. Its title must stay in the sheet, not
                // replace the reader's own (empty) title above it.
                XCTAssertFalse(app.navigationBars.containing(.button, identifier: "BackButton")
                    .matching(identifier: "0 Highlights").firstMatch.exists, "title leaked into the reader bar (\(name))")
                app.buttons["Done"].tap()
            } else {
                // Regular: an inspector column, toggled from the toolbar.
                app.buttons["Highlights"].firstMatch.tap()
            }
            XCTAssertTrue(app.navigationBars["0 Highlights"].waitForNonExistence(timeout: 5), "highlights panel closed (\(name))")

            app.buttons["Text Settings"].firstMatch.tap()
            XCTAssertTrue(app.navigationBars["Text Settings"].waitForExistence(timeout: 5))
            pause()
            snapshot(app, "\(name)-text-settings")
            if app.buttons["Done"].exists {
                app.buttons["Done"].tap()
            } else {
                // A popover: tap outside it.
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.9)).tap()
            }
            XCTAssertTrue(app.navigationBars["Text Settings"].waitForNonExistence(timeout: 5), "text settings closed (\(name))")
        }
        XCUIDevice.shared.orientation = .portrait
    }

    /// XCTest's own screenshots come out rotated and cropped in landscape, so
    /// `TEST_RUNNER_TH_PAUSE=<seconds>` holds each screen long enough for
    /// `xcrun simctl io <device> screenshot` from outside.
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
