import XCTest

/// The sign-in screen's server address: out of the way until asked for, and
/// checked before anything goes over the network. Needs no server.
final class SignInServerUITests: XCTestCase {
    func testTheServerFieldAppearsOnRequestAndRefusesPlainHTTP() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--reset", "--sign-out", "--server", "http://localhost:3000"]
        app.launch()

        let email = app.textFields["Email address"]
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        let server = app.textFields["Server"]
        XCTAssertFalse(server.exists)
        snapshot(app, "sign-in")

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Server: ")).firstMatch.tap()
        XCTAssertTrue(server.waitForExistence(timeout: 5))
        snapshot(app, "sign-in-server")

        let current = server.value as? String ?? ""
        server.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count) + "http://read.example.org")
        email.tap()
        email.typeText("reader@example.com\n")
        XCTAssertTrue(app.staticTexts["This server needs https. Plain http only works for local addresses."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["Code"].exists)
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
