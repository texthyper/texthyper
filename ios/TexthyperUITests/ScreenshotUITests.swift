import XCTest

/// The App Store and homepage screenshots, against the public-domain
/// screenshot account (`--fixtures screenshots`). `scripts/screenshots` runs
/// them per device and appearance and copies the attachments out.
///
/// The share shot is Safari's share sheet with Texthyper in it, not the card
/// that follows: in fixtures mode that always says "Saved for later".
@MainActor
final class ScreenshotUITests: XCTestCase {
    func testAppScreens() throws {
        let app = launch()
        let title = app.staticTexts["Walking"].firstMatch
        if !title.waitForExistence(timeout: 10) {
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(title.waitForExistence(timeout: 5))
        }
        sleep(6) // the launch animation and the thumbnails
        snapshot("01-list")

        title.tap()
        let opening = app.webViews.firstMatch.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "speak a word for nature")).firstMatch
        XCTAssertTrue(opening.waitForExistence(timeout: 10))
        sleep(2)
        snapshot("02-reader")

        app.buttons["Highlights"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["3 Highlights"].waitForExistence(timeout: 5))
        sleep(1)
        snapshot("03-highlights")
        if app.buttons["Done"].exists {
            app.buttons["Done"].tap()
        } else {
            app.buttons["Highlights"].firstMatch.tap()
        }
        XCTAssertTrue(app.navigationBars["3 Highlights"].waitForNonExistence(timeout: 5))

        app.buttons["Text Settings"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Text Settings"].waitForExistence(timeout: 5))
        sleep(1)
        snapshot("04-text-settings")
        if app.buttons["Done"].exists { app.buttons["Done"].tap() } else { app.buttons["Text Settings"].firstMatch.tap() }

        // Notes: from the reader back to the sections, where those are separate screens.
        let notes = app.staticTexts["Notes"].firstMatch
        for _ in 0 ..< 2 where !notes.isHittable {
            app.navigationBars.buttons.firstMatch.tap()
            sleep(1)
        }
        guard notes.isHittable else { return }
        notes.tap()
        // Not reached on the iPhone Duo, whose sidebar covers the list.
        guard app.staticTexts["Read this one again before the talk."].firstMatch.waitForExistence(timeout: 5) else {
            throw XCTSkip("Notes didn't open")
        }
        sleep(1)
        snapshot("06-notes")
    }

    func testShareSheet() throws {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Walking"].firstMatch.waitForExistence(timeout: 10))
        app.terminate()
        XCUIDevice.shared.press(.home)

        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.launch()
        let addressBar = safari.textFields.firstMatch
        XCTAssertTrue(addressBar.waitForExistence(timeout: 10))
        addressBar.tap()
        safari.typeText("https://standardebooks.org/ebooks/henry-david-thoreau/essays/text/walking\n")
        XCTAssertTrue(safari.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "speak a word for nature")).firstMatch.waitForExistence(timeout: 20))
        sleep(2)
        // iPhone Safari keeps Share inside the page menu, iPad Safari in its toolbar.
        let share = safari.buttons["Share"].firstMatch
        let more = safari.buttons["MoreMenuButton"]
        if !share.exists, !more.exists {
            throw XCTSkip("Safari here keeps Share in neither its toolbar nor its page menu (the unfolded iPhone Duo)")
        }
        if !share.exists { more.tap() }
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        share.tap()
        let activity = safari.cells["Texthyper"].firstMatch
        XCTAssertTrue(activity.waitForExistence(timeout: 10))
        sleep(1)
        snapshot("05-share")
    }

    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        // An app launched over Safari gets a "◀ Safari" back link in its status bar.
        XCUIApplication(bundleIdentifier: "com.apple.mobilesafari").terminate()
        XCUIDevice.shared.press(.home)
        XCUIDevice.shared.orientation = UIDevice.current.userInterfaceIdiom == .pad ? .landscapeLeft : .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--fixtures", "screenshots", "--reset", "-reader.selectionIntroSeen", "YES"]
        app.launch()
        return app
    }

    private func snapshot(_ name: String) {
        // The largest active screen: the inner one on an unfolded iPhone Duo, whose
        // main screen is the cover.
        let screenshots = XCUIScreen.screens.map { $0.screenshot() }
        let area = { (shot: XCUIScreenshot) in shot.image.size.width * shot.image.size.height }
        let screenshot = screenshots.max { area($0) < area($1) } ?? XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
