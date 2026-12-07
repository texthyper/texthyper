import XCTest

/// The Safari extension (extensions/web, shipped inside the app) in Safari on
/// iPhone: turn it on in Settings, log in from its page, save a page from the
/// page menu, tag it from the Saved card.
///
/// The extension's login page starts at the `DEFAULT_SERVER` in its `api.js`
/// (it can be changed there by hand, under the form), so build it against a
/// copy whose default is a dev server, and pass an account with a fresh login code
/// (`LoginCode.generate_for(user)` in `bin/rails runner`):
///
///     cp -R ../extensions/web /tmp/web && sed -i '' 's#https://app.texthyper.com#http://localhost:3000#' /tmp/web/api.js
///     TEST_RUNNER_TH_EXTENSION_EMAIL=me@example.com TEST_RUNNER_TH_EXTENSION_CODE=123456 \
///       xcodebuild -scheme TexthyperUITests -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
///       WEB_EXTENSION_DIR=/tmp/web -only-testing:TexthyperUITests/SafariExtensionUITests test
///
/// With the keyboard's predictions on, Safari never reports idle while a
/// page field has focus and every step waits a minute; turn them off first:
/// `xcrun simctl spawn booted defaults write com.apple.Preferences KeyboardPrediction -bool NO`.
final class SafariExtensionUITests: XCTestCase {
    func testSaveFromSafariPageMenu() throws {
        let env = ProcessInfo.processInfo.environment
        guard let email = env["TH_EXTENSION_EMAIL"], let code = env["TH_EXTENSION_CODE"] else {
            throw XCTSkip("Set TH_EXTENSION_EMAIL and TH_EXTENSION_CODE, and build the extension against that server")
        }
        continueAfterFailure = false
        turnOnExtension()

        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.launch()
        open("https://example.com", in: safari)
        clickExtension(in: safari)

        // Logged out, the click opens the extension's login page; logged in
        // (Safari keeps its storage across reinstalls), it saves right away
        // and the card only stays up for a few seconds.
        let sendCode = safari.buttons["Continue"]
        let saved = safari.staticTexts["Saved"]
        XCTAssertTrue(waitForEither(sendCode, saved, timeout: 20), "the click opens the login page or saves")
        if sendCode.exists {
            safari.textFields["Email address"].tap()
            safari.typeText(email)
            sendCode.tap()
            let codeField = safari.textFields["Code"]
            XCTAssertTrue(codeField.waitForExistence(timeout: 10), "the code step appears")
            codeField.tap()
            safari.typeText(code)
            safari.buttons["Log in"].tap()
            XCTAssertTrue(safari.staticTexts[email].waitForExistence(timeout: 10), "the options page shows the account")
            attachScreenshot(of: safari, named: "extension-logged-in")
            open("https://example.com", in: safari)
            clickExtension(in: safari)
        }

        XCTAssertTrue(saved.waitForExistence(timeout: 20), "the Saved card shows on the page")
        attachScreenshot(of: safari, named: "extension-saved")
        safari.buttons["Tag"].tap()
        let tags = safari.textFields.matching(NSPredicate(format: "placeholderValue BEGINSWITH 'Tags'")).firstMatch
        XCTAssertTrue(tags.waitForExistence(timeout: 5))
        // Saving a page again keeps its tags, which the field starts with.
        let tag = "safari-\(Int(Date.now.timeIntervalSince1970))"
        let existing = tags.value as? String ?? ""
        tags.tap()
        safari.typeText(existing.isEmpty || existing == tags.placeholderValue ? tag : ", \(tag)")
        safari.buttons["Add"].tap()
        let tagged = safari.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Tagged' AND label CONTAINS %@", tag)).firstMatch
        XCTAssertTrue(tagged.waitForExistence(timeout: 10), "the tag reached the server")
        attachScreenshot(of: safari, named: "extension-tagged")
    }

    /// The app's Settings knows the extension is on (iOS 26.2 and later).
    func testSettingsShowTheExtensionIsOn() {
        continueAfterFailure = false
        turnOnExtension()
        let app = XCUIApplication()
        app.launchArguments = ["--fixtures"]
        app.launch()
        let settings = app.buttons["Settings"].firstMatch
        if !settings.waitForExistence(timeout: 10) { app.navigationBars.buttons.firstMatch.tap() }
        settings.tap()
        let header = app.staticTexts["Safari Extension"]
        for _ in 0 ..< 6 where !header.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(app.staticTexts["Status, On"].waitForExistence(timeout: 5), "Settings shows the extension is on")
        XCTAssertTrue(app.buttons["Extension Settings"].exists)
        attachScreenshot(of: app, named: "app-settings-safari-extension")
    }

    /// Settings → Apps → Safari → Extensions → Texthyper → Allow Extension.
    /// Right after an install Safari may not list the extension yet, so the
    /// app is opened once first, as a person would.
    private func turnOnExtension() {
        let app = XCUIApplication()
        app.launchArguments = ["--fixtures"]
        app.launch()
        app.terminate()
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.terminate()
        settings.launch()
        tap(settings.buttons["Apps"], scrollingIn: settings)
        tap(settings.buttons["Safari"], scrollingIn: settings)
        tap(settings.cells["WEB_EXTENSIONS"], scrollingIn: settings)
        let row = settings.cells["com.texthyper.app.safari"]
        XCTAssertTrue(row.waitForExistence(timeout: 15), "Safari lists the extension")
        row.tap()
        let allow = settings.switches["Allow Extension"]
        XCTAssertTrue(allow.waitForExistence(timeout: 5))
        if allow.value as? String == "0" { allow.switches.firstMatch.tap() }
        XCTAssertEqual(allow.value as? String, "1")
        settings.terminate()
    }

    private func open(_ url: String, in safari: XCUIApplication) {
        let address = safari.textFields["TabBarItemTitle"]
        XCTAssertTrue(address.waitForExistence(timeout: 10))
        address.tap()
        safari.typeText(url + "\n")
        XCTAssertTrue(safari.links["Learn more"].waitForExistence(timeout: 20))
    }

    /// Safari on iPhone lists extensions in the page menu, left of the address.
    /// With `activeTab` it asks for no permission. On a fresh simulator
    /// Safari's first-run tips can swallow the first tap on the menu.
    private func clickExtension(in safari: XCUIApplication) {
        let item = safari.cells["Texthyper"]
        for _ in 0 ..< 3 where !item.exists {
            safari.buttons["PageFormatMenuButton"].tap()
            _ = item.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(item.exists, "Texthyper is in the page menu")
        item.tap()
    }

    private func waitForEither(_ first: XCUIElement, _ second: XCUIElement, timeout: TimeInterval) -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        while Date.now < deadline {
            if first.exists || second.exists { return true }
            usleep(250_000)
        }
        return false
    }

    private func tap(_ element: XCUIElement, scrollingIn app: XCUIApplication) {
        let element = element.firstMatch
        for _ in 0 ..< 6 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
        element.tap()
    }

    private func attachScreenshot(of app: XCUIApplication, named name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
