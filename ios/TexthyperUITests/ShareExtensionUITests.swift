import XCTest

/// Save a page from Safari through the share extension, then find it in the app.
final class ShareExtensionUITests: XCTestCase {
    func testSaveFromSafariShowsUpInTheApp() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--fixtures", "--reset"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Reading"].firstMatch.waitForExistence(timeout: 10))

        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.launch()
        let addressBar = safari.textFields.firstMatch
        XCTAssertTrue(addressBar.waitForExistence(timeout: 10))
        addressBar.tap()
        safari.typeText("https://example.com\n")
        XCTAssertTrue(safari.links["Learn more"].waitForExistence(timeout: 20))

        // iOS 26 Safari keeps Share inside the page menu.
        safari.buttons["MoreMenuButton"].tap()
        let share = safari.buttons["Share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        share.tap()
        let activity = safari.cells["Texthyper"].firstMatch
        XCTAssertTrue(activity.waitForExistence(timeout: 10), "Texthyper is in the share sheet")
        activity.tap()

        XCTAssertTrue(safari.staticTexts["Saved for later"].waitForExistence(timeout: 15))
        let shot = XCTAttachment(screenshot: safari.screenshot())
        shot.name = "share-saved"
        shot.lifetime = .keepAlways
        add(shot)
        safari.buttons["Archive"].firstMatch.tap()
        XCTAssertTrue(safari.buttons["Archived"].waitForExistence(timeout: 5))
        safari.swipeDown()

        app.activate()
        let archive = app.staticTexts["Archive"].firstMatch
        if !archive.waitForExistence(timeout: 3) { app.navigationBars.buttons.firstMatch.tap() }
        XCTAssertTrue(archive.waitForExistence(timeout: 10))
        archive.tap()
        XCTAssertTrue(app.staticTexts["Example Domain"].waitForExistence(timeout: 15), "the saved page appears in Archive")
    }
}
