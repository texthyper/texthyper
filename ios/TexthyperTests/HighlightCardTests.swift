import Testing
import UIKit
@testable import Texthyper

@MainActor
struct HighlightCardTests {
    @Test func rendersASquareShareImage() throws {
        let card = HighlightCard(quote: "Books must be read as deliberately and reservedly as they were written.", color: "green", comment: "The whole chapter in one line.", title: "Reading", byline: "Henry David Thoreau  ·  standardebooks.org")
        let image = try #require(card.image())
        #expect(image.size.width * image.scale == 1080)
        #expect(image.size.height * image.scale == 1080)
    }

    @Test func fitsALongPassage() throws {
        let quote = String(repeating: "A long passage that goes on and on about reading slowly and with care. ", count: 12)
        let card = HighlightCard(quote: quote, color: "pink", comment: nil, title: "Reading", byline: "standardebooks.org")
        let image = try #require(card.image())
        #expect(image.size.width * image.scale == 1080)
    }
}
