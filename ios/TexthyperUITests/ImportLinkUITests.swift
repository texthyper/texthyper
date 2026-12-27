import XCTest

/// Someone who installs the app before using the website has an empty
/// library and no sign of the import, which is on the web only. Home and
/// Settings point them there.
final class ImportLinkUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testEmptyLibraryOffersTheImport() {
        // No fixture file has this name, so the account comes up empty.
        let app = launch(account: "empty")
        XCTAssertTrue(app.staticTexts["Nothing to read"].waitForExistence(timeout: 10))
        XCTAssertTrue(element("import-library", in: app).waitForExistence(timeout: 5), "an empty library points to the import")
        attachScreenshot(of: app, named: "empty-home-import")

        let settings = app.buttons["Settings"].firstMatch
        if !settings.exists { app.navigationBars.buttons.firstMatch.tap() }
        settings.tap()
        XCTAssertTrue(element("Import Library", in: app).waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "settings-import")
    }

    func testStarterArticlesLeaveRoomForHowToSave() {
        let app = launch(account: "starter")
        XCTAssertTrue(app.staticTexts["Welcome to Texthyper"].waitForExistence(timeout: 10))
        XCTAssertTrue(element("import-library", in: app).waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "starter-home")

        element("how-to-save", in: app).tap()
        XCTAssertTrue(app.staticTexts["Save from Safari"].waitForExistence(timeout: 5))
    }

    /// Reading everything on Home is not a reason to suggest an import.
    func testLibraryWithArticlesDoesNotOfferIt() {
        let app = launch(account: "account")
        XCTAssertTrue(app.staticTexts["Reading"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(element("import-library", in: app).exists)
    }

    private func launch(account: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--fixtures", account, "--reset", "-reader.selectionIntroSeen", "YES"]
        app.launch()
        return app
    }

    /// SwiftUI's `Link` is a link or a button to XCUITest, depending on where it sits.
    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func attachScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
