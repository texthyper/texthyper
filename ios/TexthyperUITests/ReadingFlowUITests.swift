import XCTest

/// Marc's loop against the bundled fixture account: open an article, highlight
/// two passages, add a note to one, change the text settings.
/// Run with the TexthyperUITests scheme.
final class ReadingFlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        // One column, also on an open iPhone Duo: two pages are TwoPagesUITests'.
        app.launchArguments = ["--fixtures", "--reset", "-reader.twoPages", "NO", "-reader.selectionIntroSeen", "YES"]
        app.launch()
    }

    func testListShowsFixtureArticles() {
        XCTAssertTrue(app.staticTexts["Reading"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["2 Notes"].firstMatch.exists)
        snapshot("home")
    }

    func testOpeningATagShowsItsArticles() {
        XCTAssertTrue(app.staticTexts["Reading"].firstMatch.waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        let tag = app.staticTexts["reading"].firstMatch
        XCTAssertTrue(tag.waitForExistence(timeout: 5))
        tag.tap()
        XCTAssertTrue(app.navigationBars["reading"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Reading"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["The Energies of Men"].exists)
        snapshot("tag")
    }

    func testHighlightTwoPassagesAndCommentOnOne() {
        let title = app.staticTexts["The Energies of Men"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()

        let webView = app.webViews.firstMatch
        XCTAssertTrue(webView.waitForExistence(timeout: 10))
        let firstWord = webView.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Though it would seem")).firstMatch
        XCTAssertTrue(firstWord.waitForExistence(timeout: 10))
        XCTAssertTrue(firstWord.isHittable)
        sleep(1)
        snapshot("reader")

        // Sliding a finger along a line highlights what it passes, with
        // nothing popping up.
        firstWord.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.1))
            .press(forDuration: 0.05, thenDragTo: firstWord.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.1)))
        XCTAssertFalse(toolbarNote.waitForExistence(timeout: 2), "a new highlight shows no toolbar")
        snapshot("slide-highlight")

        // Highlight another and attach a note. (Stays on the first screen:
        // WebKit's accessibility frames drift after a scripted scroll.)
        let secondWord = webView.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "It states that")).firstMatch
        XCTAssertTrue(secondWord.waitForExistence(timeout: 5))
        // A long press selects a word with handles and the menu; Highlight
        // there stores it. Tapping a highlight brings up its toolbar.
        // (A fixed point: the highlight splits the paragraph's element. On its
        // first line: the middle of the frame can fall between two lines.)
        // (Measured from the web view, not the app: an open iPhone Duo is
        // landscape, but its app element reports a portrait frame.)
        let frame = secondWord.frame
        let page = webView.frame
        let word = webView.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.minX - page.minX + frame.width * 0.3, dy: frame.minY - page.minY + 14))
        word.press(forDuration: 1.2)
        let highlight = app.descendants(matching: .any)["Highlight"].firstMatch
        // A scripted press selects but doesn't always bring up the menu; a
        // tap on the selection does, as it does for a finger.
        if !highlight.waitForExistence(timeout: 2) { word.tap() }
        XCTAssertTrue(highlight.waitForExistence(timeout: 5), "the selection's menu offers Highlight")
        XCTAssertTrue(app.descendants(matching: .any)["Copy"].firstMatch.exists, "and keeps the system's Copy")
        snapshot("selection-menu")
        highlight.tap()
        sleep(1)
        word.tap()
        XCTAssertTrue(toolbarNote.waitForExistence(timeout: 5), "tapping a highlight shows its toolbar")
        snapshot("highlight-toolbar")
        toolbarNote.tap()

        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.typeText("Second wind is real.")
        snapshot("note-editor")
        app.buttons["Save"].tap()

        // The panel lists both, with the note. (The taps above may have
        // hidden the bottom bar; a tap on the page brings it back.)
        if !app.buttons["Highlights"].firstMatch.waitForExistence(timeout: 2) {
            margin(of: webView).tap()
        }
        app.buttons["Highlights"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["2 Highlights"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Second wind is real."].exists)
        snapshot("highlights-panel")
    }

    /// With text selected, a sideways drag is a handle being moved, not a
    /// slide: it must not paint a highlight of its own (build 307 did).
    func testDraggingFromASelectionDoesNotHighlight() {
        let title = app.staticTexts["The Energies of Men"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        let webView = app.webViews.firstMatch
        let paragraph = webView.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "It states that")).firstMatch
        XCTAssertTrue(paragraph.waitForExistence(timeout: 10))
        sleep(1)

        let frame = paragraph.frame
        let page = webView.frame
        let word = webView.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.minX - page.minX + frame.width * 0.3, dy: frame.minY - page.minY + 14))
        word.press(forDuration: 1.2)
        sleep(1)
        word.press(forDuration: 0.05, thenDragTo: word.withOffset(CGVector(dx: 150, dy: 0)))
        sleep(1)
        margin(of: webView).tap()
        sleep(1)

        let highlights = app.buttons["Highlights"].firstMatch
        if !highlights.waitForExistence(timeout: 2) {
            margin(of: webView).tap()
        }
        highlights.tap()
        XCTAssertTrue(app.staticTexts["No highlights"].waitForExistence(timeout: 5), "no highlight was made")
    }

    /// A double tap on a paragraph highlights all of it and opens its
    /// toolbar; doing it again finds the same highlight, not a second one.
    func testDoubleTapHighlightsAParagraph() {
        let title = app.staticTexts["The Energies of Men"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        let webView = app.webViews.firstMatch
        let paragraph = webView.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "It states that")).firstMatch
        XCTAssertTrue(paragraph.waitForExistence(timeout: 10))
        sleep(1)

        let spot = paragraph.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        spot.doubleTap()
        XCTAssertTrue(app.descendants(matching: .any)["highlight-toolbar"].firstMatch.waitForExistence(timeout: 5), "the new highlight's toolbar opens")
        sleep(1)
        XCTAssertFalse(app.descendants(matching: .any)["Highlight"].firstMatch.exists, "no word stays selected with its menu")
        snapshot("double-tap-paragraph")

        margin(of: webView).tap()
        sleep(1)
        spot.doubleTap()
        XCTAssertTrue(toolbarNote.waitForExistence(timeout: 5), "a double tap on the highlight shows its toolbar")
        margin(of: webView).tap()
        sleep(1)

        let highlights = app.buttons["Highlights"].firstMatch
        if !highlights.waitForExistence(timeout: 2) {
            margin(of: webView).tap()
        }
        highlights.tap()
        XCTAssertTrue(app.navigationBars["1 Highlight"].waitForExistence(timeout: 5), "one highlight, not two")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "It states that “second wind” is a reality")).firstMatch.exists, "the whole paragraph")
    }

    func testTextSettingsSwitchTheme() {
        let title = app.staticTexts["The Energies of Men"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        XCTAssertTrue(app.webViews.firstMatch.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Though it would seem")).firstMatch.waitForExistence(timeout: 10))

        app.buttons["Text Settings"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Text Settings"].waitForExistence(timeout: 5))
        app.buttons["Sepia"].tap()
        let justify = app.switches["Justify Text"].firstMatch
        if !justify.exists { app.swipeUp() }
        XCTAssertTrue(justify.waitForExistence(timeout: 5))
        justify.tap()
        sleep(1)
        snapshot("text-settings-sepia")
    }

    /// Dragging across the page is for highlighting, never for going back.
    func testSwipingAcrossTheReaderStaysInTheArticle() {
        let title = app.staticTexts["The Energies of Men"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        let webView = app.webViews.firstMatch
        XCTAssertTrue(webView.waitForExistence(timeout: 10))
        sleep(1)

        // Across the middle of the page, then in from the left edge.
        webView.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: webView.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        webView.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: webView.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        sleep(1)
        XCTAssertTrue(webView.exists, "still in the reader")
        snapshot("after-swipes")

        // The back button still works, and swiping back works again elsewhere.
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
    }

    /// A dark reader theme makes the list dark too, instead of flipping back.
    func testReaderThemeCarriesToTheList() {
        let title = app.staticTexts["The Energies of Men"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 10))
        app.buttons["Text Settings"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Text Settings"].waitForExistence(timeout: 5))
        app.buttons["Dark"].tap()
        app.buttons["Done"].firstMatch.tap()
        sleep(1)
        snapshot("reader-dark")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        sleep(1)
        snapshot("list-after-dark-reader")
    }

    private var toolbarNote: XCUIElement { app.buttons["Note"].firstMatch }


    /// A point in the page's right margin, beside the text. Not the last few
    /// points: where the page doesn't reach the screen's edge (an open iPhone
    /// Duo, an iPad) those belong to the scroll indicator, which swallows taps.
    private func margin(of webView: XCUIElement) -> XCUICoordinate {
        webView.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -12, dy: 0))
    }

    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
