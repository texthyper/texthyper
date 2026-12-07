import Foundation
import Testing
@testable import Texthyper
import TexthyperKit
import WebKit

/// Runs the real page (our stylesheet, the shared reader.js, the bridge) in a
/// WKWebView and drives it the way ReaderView does.
@MainActor
struct ReaderBridgeTests {
    @Test func paintsFixtureHighlightsAndDescribesSelections() async throws {
        let dto = try await FixtureAPIClient(store: FixtureStore()).article(id: "101")
        let article = Article(dto: dto)
        let highlights = try #require(dto.highlights)

        let harness = try await Harness(article: article, contentHTML: #require(dto.contentHTML))
        let results = await harness.controller.paintAll(highlights)

        #expect(results.count == 2)
        #expect(results["501"]?.orphaned == false)
        #expect(results["502"]?.orphaned == false)
        // The fixture offsets are approximate, so anchoring falls back to the quote.
        #expect(results.values.allSatisfy { $0.method == "quote" || $0.method == "position" })

        let markCount = try await harness.evaluate("document.querySelectorAll('mark.th-highlight').length") as? Int
        #expect(markCount == 2)
        let commented = try await harness.evaluate("document.querySelector('mark[data-highlight-id=\"502\"]').dataset.comment") as? String
        #expect(commented == "true")

        // Select the first paragraph's opening words and ask the bridge to describe it.
        _ = try await harness.evaluate("""
        (() => {
          const p = document.querySelector('#article p');
          const range = document.createRange();
          range.setStart(p.firstChild, 0);
          range.setEnd(p.firstChild, 18);
          const selection = document.getSelection();
          selection.removeAllRanges();
          selection.addRange(range);
          return true;
        })()
        """)
        let selection = try #require(await harness.controller.currentSelection())
        #expect(selection.quote.exact == "With a little more")
        #expect(selection.position.start == 0)
        #expect(selection.position.end == 18)
        #expect(selection.quote.suffix.hasPrefix(" deliberation"))

        // Removing a highlight unpaints it.
        harness.controller.remove(id: "501")
        try await Task.sleep(for: .milliseconds(200))
        let remaining = try await harness.evaluate("document.querySelectorAll('mark.th-highlight').length") as? Int
        #expect(remaining == 1)
    }

    @Test func orphanedHighlightIsReportedNotPainted() async throws {
        let dto = try await FixtureAPIClient(store: FixtureStore()).article(id: "103")
        let harness = try await Harness(article: Article(dto: dto), contentHTML: #require(dto.contentHTML))
        let results = try await harness.controller.paintAll(#require(dto.highlights))
        #expect(results["503"]?.orphaned == false)
        #expect(results["504"]?.orphaned == true)
        let markIDs = try await harness.evaluate("Array.from(document.querySelectorAll('mark.th-highlight')).map(m => m.dataset.highlightId)") as? [String]
        #expect(markIDs == ["503"])
    }

    @Test func settingsChangeTheme() async throws {
        let dto = try await FixtureAPIClient(store: FixtureStore()).article(id: "106")
        let harness = try await Harness(article: Article(dto: dto), contentHTML: #require(dto.contentHTML))
        harness.controller.applySettings(["theme": "sepia", "fontSize": 22, "justify": true])
        try await Task.sleep(for: .milliseconds(200))
        #expect(try await harness.evaluate("document.documentElement.dataset.theme") as? String == "sepia")
        #expect(try await harness.evaluate("getComputedStyle(document.body).fontSize") as? String == "22px")
        #expect(try await harness.evaluate("getComputedStyle(document.querySelector('article')).textAlign") as? String == "justify")
    }

    /// The canvas behind the page (what shows while WebKit is still rendering a
    /// scrolled-to tile) must take the theme too, or dark mode flashes white.
    @Test func darkThemeColoursTheCanvas() async throws {
        let dto = try await FixtureAPIClient(store: FixtureStore()).article(id: "106")
        let harness = try await Harness(article: Article(dto: dto), contentHTML: #require(dto.contentHTML))
        harness.controller.applySettings(["theme": "dark"])
        try await Task.sleep(for: .milliseconds(200))
        #expect(try await harness.evaluate("getComputedStyle(document.documentElement).backgroundColor") as? String == "rgb(22, 22, 22)")
        #expect(try await harness.evaluate("getComputedStyle(document.documentElement).colorScheme") as? String == "dark")
    }

    /// Two pages on the iPhone Duo's open display: the text is laid out in
    /// pairs of columns, a turn shows the next pair, and the reading position
    /// survives the turn, another text size and going back to one column.
    @Test func twoPagesTurnAndKeepThePlace() async throws {
        let dto = try await FixtureAPIClient(store: FixtureStore()).article(id: "102")
        let harness = try await Harness(
            article: Article(dto: dto), contentHTML: #require(dto.contentHTML),
            size: CGSize(width: 951, height: 669), settings: ["theme": "light", "spread": true]
        )
        harness.controller.spread = .init(left: 0, width: 951, top: 50, bottom: 20)
        try await Task.sleep(for: .milliseconds(300))

        #expect(harness.controller.pages > 3)
        #expect(harness.controller.page == 0)
        #expect(try await harness.evaluate("getComputedStyle(document.querySelector('main')).columnCount") as? String == "2")
        // Nothing scrolls: the pages are turned, not dragged.
        #expect(try await harness.evaluate("document.documentElement.scrollWidth <= window.innerWidth && document.documentElement.scrollHeight <= window.innerHeight") as? Bool == true)
        #expect(!harness.controller.canTurn(-1))
        #expect(await harness.controller.turnPage(-1, animated: false) == false)

        #expect(await harness.controller.turnPage(1, animated: false))
        #expect(await harness.controller.turnPage(1, animated: false))
        try await Task.sleep(for: .milliseconds(200))
        #expect(harness.controller.page == 2)
        let metrics = try #require(await harness.evaluate("window.texthyper.metrics()") as? [String: Any])
        let position = try #require(metrics["position"] as? Int)
        #expect(position > 500)
        #expect(metrics["fraction"] as? Double == 2 / Double(harness.controller.pages - 1))
        // The passage at the top of the left page really is on screen there.
        let onLeftPage = "(() => { const r = window.texthyperReader.rangeFor({ start: \(position), end: \(position + 1) }).getClientRects()[0]; return r.left > 0 && r.left < 475 && r.top < 120; })()"
        #expect(try await harness.evaluate(onLeftPage) as? Bool == true)

        // A look at the next pages, for the picture a turning page is made
        // of, is not a turn: the reader is still where they were.
        await harness.controller.peek(3)
        #expect(try await harness.evaluate(onLeftPage) as? Bool == false)
        #expect(harness.controller.page == 2)
        await harness.controller.peek(nil)
        #expect(try await harness.evaluate(onLeftPage) as? Bool == true)
        #expect(try await harness.evaluate("window.texthyper.metrics().position") as? Int == position)

        // A larger text size makes more pages; the same passage is still showing.
        let pages = harness.controller.pages
        harness.controller.applySettings(["theme": "light", "fontSize": 26])
        try await Task.sleep(for: .milliseconds(300))
        #expect(harness.controller.pages > pages)
        #expect(harness.controller.page > 2)
        let stillShowing = "(() => { const r = window.texthyperReader.rangeFor({ start: \(position), end: \(position + 1) }).getClientRects()[0]; return r.left > 0 && r.left < 951; })()"
        #expect(try await harness.evaluate(stillShowing) as? Bool == true)

        // Folded again: one column, scrolled to that passage.
        harness.controller.spread = nil
        try await Task.sleep(for: .milliseconds(300))
        #expect(try await harness.evaluate("getComputedStyle(document.querySelector('main')).columnCount") as? String == "auto")
        #expect(try await harness.evaluate("window.scrollY > 1000") as? Bool == true)
        #expect(try await harness.evaluate("Math.abs(window.texthyper.metrics().position - \(position)) < 80") as? Bool == true)
    }

    /// The last pair of pages is reachable and counts as the end of the article.
    @Test func twoPagesEndAtTheFooter() async throws {
        let dto = try await FixtureAPIClient(store: FixtureStore()).article(id: "106")
        let harness = try await Harness(
            article: Article(dto: dto), contentHTML: #require(dto.contentHTML),
            size: CGSize(width: 951, height: 669), settings: ["theme": "light", "spread": true]
        )
        harness.controller.spread = .init(left: 35, width: 880, top: 0, bottom: 0)
        try await Task.sleep(for: .milliseconds(300))
        while await harness.controller.turnPage(1, animated: false) {}
        try await Task.sleep(for: .milliseconds(200))
        #expect(harness.controller.page == harness.controller.pages - 1)
        let footer = "(() => { const r = document.querySelector('.th-footer').getBoundingClientRect(); return r.left >= 35 && r.right <= 915; })()"
        #expect(try await harness.evaluate(footer) as? Bool == true)
        #expect(try await harness.evaluate("window.texthyper.metrics().fraction") as? Double == 1)
    }

    /// A web view wired to a ReaderController, loaded and ready.
    @MainActor
    final class Harness: NSObject, WKScriptMessageHandler {
        let controller = ReaderController()
        let webView: WKWebView
        private var readyContinuation: CheckedContinuation<Void, Never>?

        init(article: Article, contentHTML: String, size: CGSize = CGSize(width: 390, height: 844), settings: [String: Any] = ["theme": "light"]) async throws {
            let storage = ArticleStorage.temporary()
            let configuration = WKWebViewConfiguration()
            configuration.setURLSchemeHandler(ReaderSchemeHandler(storage: storage), forURLScheme: ReaderSchemeHandler.scheme)
            webView = WKWebView(frame: CGRect(origin: .zero, size: size), configuration: configuration)
            super.init()
            configuration.userContentController.add(self, name: "texthyper")
            controller.attach(webView)

            let html = ReaderPage.html(for: article, contentHTML: contentHTML, storage: storage, settings: settings)
            await withCheckedContinuation { continuation in
                readyContinuation = continuation
                controller.onReady = { [weak self] in
                    self?.readyContinuation?.resume()
                    self?.readyContinuation = nil
                }
                webView.loadHTMLString(html, baseURL: ReaderPage.baseURL(articleID: article.id))
            }
        }

        func evaluate(_ script: String) async throws -> Any? {
            try await webView.evaluateJavaScript(script)
        }

        func userContentController(_: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any] else { return }
            controller.receive(body)
        }
    }
}
