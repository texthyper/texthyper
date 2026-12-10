import Testing
@testable import TexthyperKit

struct ArticleTextTests {
    @Test func splitsBlocksIntoParagraphs() {
        let html = """
        <h2>On Walking</h2><p>I wish to speak a word for <em>Nature</em>,
        for absolute freedom.</p><ul><li>One</li><li>Two</li></ul>
        <blockquote><p>A quote</p></blockquote>
        """
        #expect(ArticleText(html: html).paragraphs == ["On Walking", "I wish to speak a word for Nature, for absolute freedom.", "One", "Two", "A quote"])
    }

    @Test func dropsCodeScriptsAndComments() {
        let html = "<p>Before</p><!-- a\nnote --><pre><code>let x = 1\nlet y = 2</code></pre><script>alert(1)</script><style>p{}</style><p>After</p>"
        #expect(ArticleText(html: html).paragraphs == ["Before", "After"])
    }

    @Test func decodesEntities() {
        let html = "<p>Fish &amp; chips&nbsp;&mdash; &#8220;fresh&#x201D; &unknown; a&b</p>"
        #expect(ArticleText(html: html).paragraphs == ["Fish & chips — “fresh” &unknown; a&b"])
    }

    @Test func prefixKeepsWholeParagraphsAndCutsTheLastLongOne() {
        let long = Array(repeating: "word", count: 100).joined(separator: " ")
        let text = ArticleText(paragraphs: ["one two three", long, "never"])
        let prefix = text.prefix(words: 50)
        #expect(prefix.paragraphs.count == 2)
        #expect(prefix.paragraphs[0] == "one two three")
        #expect(prefix.paragraphs[1].hasSuffix("…"))
        #expect(prefix.wordCount == 50)
    }
}

struct KeyPointsStorageTests {
    @Test func keptPerContentVersion() throws {
        let storage = ArticleStorage.temporary()
        defer { storage.deleteAll() }
        try storage.writeKeyPoints(KeyPoints(contentVersion: "v1", points: ["A", "B"], partial: false), articleID: "1")
        #expect(storage.keyPoints(articleID: "1", contentVersion: "v1")?.points == ["A", "B"])
        #expect(storage.keyPoints(articleID: "1", contentVersion: "v2") == nil)
        #expect(storage.keyPoints(articleID: "2", contentVersion: "v1") == nil)
    }
}
