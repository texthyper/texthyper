import Foundation
import Testing
@testable import Texthyper
import TexthyperKit

struct ReaderPageTests {
    @Test func rewritesOnlyImagesWeHaveOffline() {
        let html = #"<p>Hi</p><img src="https://cdn.example.com/a.jpg"><img src='https://cdn.example.com/b.png'>"#
        let manifest = ["https://cdn.example.com/a.jpg": "abc.jpg"]
        let result = ReaderPage.rewriteImages(in: html, manifest: manifest)
        #expect(result.contains(#"src="images/abc.jpg""#))
        #expect(result.contains("https://cdn.example.com/b.png"))
    }

    @Test func escapesTitleAndByline() {
        let now = Date()
        let article = Article(dto: ArticleDTO(id: "1", url: "https://example.com/x", title: "Tom & <Jerry>", author: "A \"B\"", savedAt: now, createdAt: now, updatedAt: now))
        let html = ReaderPage.html(for: article, contentHTML: "<p>x</p>", storage: .temporary(), settings: ["theme": "light"])
        #expect(html.contains("Tom &amp; &lt;Jerry&gt;"))
        #expect(html.contains("By A &quot;B&quot;"))
        #expect(html.contains(#"<script type="module" src="/reader/bridge.js"></script>"#))
    }

    /// The bridge runs after the first paint, so the document itself carries
    /// the theme and typography; otherwise a dark reader opens light for a frame.
    @Test @MainActor func documentCarriesInitialSettings() {
        let now = Date()
        let article = Article(dto: ArticleDTO(id: "1", url: "https://example.com/x", title: "T", savedAt: now, createdAt: now, updatedAt: now))
        let settings = ReaderSettings(defaults: UserDefaults(suiteName: "ReaderPageTests.\(UUID())")!)
        settings.theme = .dark
        settings.justify = true
        let html = ReaderPage.html(for: article, contentHTML: "<p>x</p>", storage: .temporary(), settings: settings.pageSettings(colorScheme: .light))
        #expect(html.contains(#"<html lang="en" data-theme="dark">"#))
        #expect(html.contains("--th-size: \(settings.fontSizePixels)px"))
        #expect(html.contains("--th-align: justify"))
        #expect(html.contains("--th-font: \(settings.font.css)"))
    }

    /// A saved YouTube video shows its thumbnail above the description, as a
    /// link to the video and outside the text highlights anchor to.
    @Test func showsAYouTubeVideoAboveTheArticle() throws {
        let now = Date()
        let article = Article(dto: ArticleDTO(id: "1", url: "https://youtu.be/dQw4w9WgXcQ", title: "T", siteName: "YouTube", savedAt: now, createdAt: now, updatedAt: now))
        let html = ReaderPage.html(for: article, contentHTML: "<p>About</p>", storage: .temporary(), settings: [:])
        let video = try #require(html.range(of: #"<a class="th-video" href="https://www.youtube.com/watch?v=dQw4w9WgXcQ""#))
        let body = try #require(html.range(of: #"<article id="article">"#))
        #expect(video.upperBound < body.lowerBound)
        #expect(html.contains("https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg"))

        let page = Article(dto: ArticleDTO(id: "2", url: "https://example.com/watch?v=dQw4w9WgXcQ", title: "T", savedAt: now, createdAt: now, updatedAt: now))
        #expect(!ReaderPage.html(for: page, contentHTML: "<p>x</p>", storage: .temporary(), settings: [:]).contains("th-video\""))
    }

    @Test func imageURLsAreFoundInDocumentOrderWithoutDuplicates() {
        let html = #"<img src="https://a.test/1.png"><img src="/relative.png"><img src="https://a.test/2.png"><img src="https://a.test/1.png">"#
        let urls = ArticleStorage.imageURLs(in: html).map(\.absoluteString)
        #expect(urls == ["https://a.test/1.png", "https://a.test/2.png"])
    }
}
