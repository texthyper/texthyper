import XCTest

/// The loop against a running Rails server. Skipped unless the server is given:
///
///     TEST_RUNNER_TH_SERVER=http://localhost:3000 TEST_RUNNER_TH_EMAIL=… TEST_RUNNER_TH_CODE=… \
///       xcodebuild -scheme TexthyperUITests -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
///
/// Signing in is by emailed code, so TH_CODE must be a code the server
/// accepts: set `app_review.email` / `app_review.code` in the development
/// credentials (AppReview on the Rails side) and use that account.
/// The account needs at least one extracted article. The test signs in, opens
/// the newest article, highlights a word, saves a link and signs out.
final class RealServerUITests: XCTestCase {
    func testSignInReadHighlightAndSave() throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TH_SERVER"] else { throw XCTSkip("Set TH_SERVER to run against a Rails server") }
        let email = env["TH_EMAIL"] ?? "ios@example.com"
        let code = env["TH_CODE"] ?? "000000"
        continueAfterFailure = false

        let app = XCUIApplication()
        // Highlights the old way, on lift: these tests are about sync, and
        // `ReadingFlowUITests` covers the selection menu.
        app.launchArguments = ["--reset", "--sign-out", "--server", server, "-reader.highlightOnLift", "YES", "-reader.selectionIntroSeen", "YES"]
        app.launch()

        // Sign in.
        XCTAssertTrue(app.textFields["Email address"].waitForExistence(timeout: 10))
        let emailField = app.textFields["Email address"]
        emailField.tap()
        emailField.typeText(email)
        app.buttons["Continue"].tap()
        let codeField = app.textFields["Code"]
        XCTAssertTrue(codeField.waitForExistence(timeout: 10))
        codeField.tap()
        codeField.typeText(code)
        // The simulator may offer to save the login; decline whenever it shows up.
        addUIInterruptionMonitor(withDescription: "Save Password") { alert in
            let notNow = alert.buttons["Not Now"]
            guard notNow.exists else { return false }
            notNow.tap()
            return true
        }
        if app.buttons["Log In"].isEnabled { app.buttons["Log In"].tap() }

        // The first sync fills the list.
        let firstRow = app.cells.firstMatch
        XCTAssertTrue(firstRow.waitForExistence(timeout: 30), "articles arrive from the server")
        let notNow = app.buttons["Not Now"]
        if notNow.waitForExistence(timeout: 5) { notNow.tap() }
        snapshot("server-home")

        // Open the newest article and wait for its text.
        firstRow.tap()
        let webView = app.webViews.firstMatch
        if !webView.waitForExistence(timeout: 5) {
            // The password prompt may have swallowed the first tap.
            if notNow.exists { notNow.tap() }
            firstRow.tap()
        }
        XCTAssertTrue(webView.waitForExistence(timeout: 20))
        let paragraph = webView.staticTexts.matching(NSPredicate(format: "label MATCHES %@", ".{80,}")).firstMatch
        XCTAssertTrue(paragraph.waitForExistence(timeout: 30), "the article body downloaded")
        sleep(1)
        snapshot("server-reader")

        // Highlight a word of the body. Real articles are full of links, which
        // a long press does not select, so try a few spots in the paragraph.
        let toolbarNote = app.buttons["Note"].firstMatch
        for offset in [CGVector(dx: 0.5, dy: 0.5), CGVector(dx: 0.3, dy: 0.3), CGVector(dx: 0.6, dy: 0.7), CGVector(dx: 0.2, dy: 0.9)] where !toolbarNote.exists {
            paragraph.coordinate(withNormalizedOffset: offset).press(forDuration: 1.2)
            _ = toolbarNote.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(toolbarNote.waitForExistence(timeout: 5), "the highlight toolbar shows by the selection")
        // The highlight is stored when the selection ends: a tap in the margin.
        webView.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap()
        sleep(2)
        snapshot("server-highlight")
        app.navigationBars.buttons.firstMatch.tap()

        // Save a link from the sections list.
        let addLink = app.buttons["Add Link"].firstMatch
        if !addLink.waitForExistence(timeout: 3) { app.navigationBars.buttons.firstMatch.tap() }
        XCTAssertTrue(addLink.waitForExistence(timeout: 5))
        addLink.tap()
        let urlField = app.textFields.firstMatch
        XCTAssertTrue(urlField.waitForExistence(timeout: 5))
        urlField.tap()
        urlField.typeText("https://www.gutenberg.org/cache/epub/1342/pg1342-images.html#chap01")
        app.buttons["Save"].tap()
        sleep(2)
        app.staticTexts["Home"].firstMatch.tap()
        let saved = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "gutenberg")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 15), "the saved link is in Home, pending or extracted")
        snapshot("server-saved-link")
    }

    /// Offline is simulated by pointing the app at a port nobody listens on:
    /// read a downloaded article, highlight twice, note one, then come back
    /// and let the queue upload. Check the result with `GET /articles/:id/highlights`.
    func testOfflineHighlightsUploadWhenBackOnline() throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TH_SERVER"] else { throw XCTSkip("Set TH_SERVER to run against a Rails server") }
        let email = env["TH_EMAIL"] ?? "ios@example.com"
        let code = env["TH_CODE"] ?? "000000"
        continueAfterFailure = false

        // Online: sign in and open the newest article so its text is on disk.
        var app = XCUIApplication()
        app.launchArguments = ["--reset", "--sign-out", "--server", server, "-reader.highlightOnLift", "YES", "-reader.selectionIntroSeen", "YES"]
        app.launch()
        addUIInterruptionMonitor(withDescription: "Save Password") { alert in
            guard alert.buttons["Not Now"].exists else { return false }
            alert.buttons["Not Now"].tap()
            return true
        }
        XCTAssertTrue(app.textFields["Email address"].waitForExistence(timeout: 10))
        app.textFields["Email address"].tap()
        app.textFields["Email address"].typeText(email)
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.textFields["Code"].waitForExistence(timeout: 10))
        app.textFields["Code"].tap()
        app.textFields["Code"].typeText(code)
        if app.buttons["Log In"].isEnabled { app.buttons["Log In"].tap() }
        let firstRow = app.cells.firstMatch
        XCTAssertTrue(firstRow.waitForExistence(timeout: 30))
        let notNow = app.buttons["Not Now"]
        if notNow.waitForExistence(timeout: 5) { notNow.tap() }
        firstRow.tap()
        if !app.webViews.firstMatch.waitForExistence(timeout: 5) {
            if notNow.exists { notNow.tap() }
            firstRow.tap()
        }
        XCTAssertTrue(app.webViews.firstMatch.staticTexts.matching(NSPredicate(format: "label MATCHES %@", ".{80,}")).firstMatch.waitForExistence(timeout: 30))
        sleep(2)
        app.terminate()

        // Offline: the server is unreachable, the article still opens.
        app = XCUIApplication()
        app.launchArguments = ["--server", "http://localhost:1"]
        app.launch()
        XCTAssertTrue(firstRow.waitForExistence(timeout: 10))
        firstRow.tap()
        let webView = app.webViews.firstMatch
        let paragraph = webView.staticTexts.matching(NSPredicate(format: "label MATCHES %@", ".{80,}")).firstMatch
        XCTAssertTrue(paragraph.waitForExistence(timeout: 15), "the downloaded article opens offline")
        sleep(1)

        let toolbarNote = app.buttons["Note"].firstMatch
        for offset in [CGVector(dx: 0.5, dy: 0.5), CGVector(dx: 0.3, dy: 0.3), CGVector(dx: 0.6, dy: 0.7)] where !toolbarNote.exists {
            paragraph.coordinate(withNormalizedOffset: offset).press(forDuration: 1.2)
            _ = toolbarNote.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(toolbarNote.exists, "first offline highlight")
        webView.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap()
        XCTAssertTrue(toolbarNote.waitForNonExistence(timeout: 5))

        let highlightNote = toolbarNote
        for offset in [CGVector(dx: 0.2, dy: 0.9), CGVector(dx: 0.7, dy: 0.1), CGVector(dx: 0.4, dy: 0.8)] where !highlightNote.exists {
            paragraph.coordinate(withNormalizedOffset: offset).press(forDuration: 1.2)
            _ = highlightNote.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(highlightNote.exists, "second offline highlight with a note")
        highlightNote.tap()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.typeText("Written offline.")
        app.buttons["Save"].tap()
        sleep(1)
        snapshot("offline-highlights")
        app.terminate()

        // Back online: the queue uploads on launch.
        app = XCUIApplication()
        app.launchArguments = ["--server", server, "-reader.highlightOnLift", "YES", "-reader.selectionIntroSeen", "YES"]
        app.launch()
        XCTAssertTrue(firstRow.waitForExistence(timeout: 10))
        sleep(8)
        let settings = app.buttons["Settings"].firstMatch
        if !settings.exists { app.navigationBars.buttons.firstMatch.tap() }
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        XCTAssertTrue(app.staticTexts["Last synced"].waitForExistence(timeout: 20), "the sync after coming back succeeded")
        XCTAssertFalse(app.staticTexts["You are offline."].exists, "no sync error is shown")
        snapshot("back-online-settings")
    }

    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIApplication().screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
