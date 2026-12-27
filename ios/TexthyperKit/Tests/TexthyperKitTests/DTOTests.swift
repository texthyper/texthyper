import Foundation
import Testing
@testable import TexthyperKit

/// The JSON shapes from the Rails repo's docs/openapi.yml decode as expected.
struct DTOTests {
    @Test func decodesArticleAsDocumented() throws {
        let json = """
        {
          "id": 42, "url": "https://standardebooks.org/ebooks/ralph-waldo-emerson/essays/text/self-reliance",
          "title": "Self-Reliance", "author": "Ralph Waldo Emerson", "site_name": "standardebooks.org",
          "domain": "standardebooks.org", "excerpt": "An essay from 1841.", "word_count": 11000, "reading_time": 44,
          "lead_image_url": "https://texthyper.example/lead.jpg", "favicon_url": null,
          "status": "ready", "error_message": null, "liked": false, "liked_at": null,
          "archived": false, "archived_at": null, "folder_id": null, "tags": ["management"],
          "starter": true, "highlights_count": 2,
          "progress": { "fraction": 0.4, "position": 120, "updated_at": "2026-10-25T10:00:00.000Z" },
          "saved_at": "2026-10-24T09:12:00.000Z", "published_at": "2016-10-24T00:00:00.000Z", "revision": 10,
          "created_at": "2026-10-24T09:12:00.000Z", "updated_at": "2026-10-25T10:00:00.000Z"
        }
        """
        let article = try APIJSON.decoder.decode(ArticleDTO.self, from: Data(json.utf8))
        #expect(article.id == "42")
        #expect(article.thumbnailURL == "https://texthyper.example/lead.jpg")
        #expect(article.highlightCount == 2)
        #expect(article.progress?.position == 120)
        #expect(article.progress?.updatedAt != nil)
        #expect(article.folderID == nil)
        #expect(article.tags == ["management"])
        #expect(article.starter)
    }

    @Test func decodesSyncWithIntegerCursorAndTombstones() throws {
        let json = """
        {
          "articles": [], "highlights": [], "folders": [], "tags": [{ "id": 3, "name": "ai", "article_count": 1 }],
          "deletions": [ { "record_type": "article", "record_id": 42, "revision": 130, "deleted_at": "2026-10-25T10:00:00Z" } ],
          "cursor": 131, "has_more": false
        }
        """
        let sync = try APIJSON.decoder.decode(SyncResponse.self, from: Data(json.utf8))
        #expect(sync.cursor == "131")
        #expect(sync.deletions == [Tombstone(type: .article, id: "42")])
        #expect(sync.tags.first?.name == "ai")
    }

    @Test func decodesHighlightWithOnlyAnExactQuote() throws {
        let json = """
        { "id": 7, "article_id": 42, "quote": { "exact": "somewhere in the book" }, "position": {},
          "content_version": null, "color": "yellow", "comment": null }
        """
        let highlight = try APIJSON.decoder.decode(HighlightDTO.self, from: Data(json.utf8))
        #expect(highlight.quote == QuoteSelector(exact: "somewhere in the book"))
        #expect(highlight.position == PositionSelector(start: 0, end: 0))
    }

    @Test func encodesProgressPatchWithTimestamp() throws {
        let patch = ArticlePatch(folderID: .some(nil), progress: ProgressDTO(fraction: 0.5, position: 10, updatedAt: Date(timeIntervalSince1970: 0)))
        let data = try APIJSON.encoder.encode(patch)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["folder_id"] is NSNull)
        let progress = try #require(object["progress"] as? [String: Any])
        #expect(progress["updated_at"] as? String == "1970-01-01T00:00:00.000Z")
        #expect(progress["position"] as? Int == 10)
    }

    @Test func encodesReportWithTheServersProblemNames() throws {
        #expect(ArticleReportInput.Problem.allCases.map(\.rawValue) == ["formatting", "images", "missing_text", "wrong_page", "other"])
        let data = try APIJSON.encoder.encode(ArticleReportInput(problem: .missingText, appVersion: "1.4"))
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["problem"] as? String == "missing_text")
        #expect(object["app_version"] as? String == "1.4")
        #expect(object["comment"] == nil)
    }
}
