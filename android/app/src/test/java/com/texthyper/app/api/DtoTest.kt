package com.texthyper.app.api

import java.time.Instant
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DtoTest {
    @Test
    fun decodesArticleAsDocumented() {
        val json = """
            {
              "id": 42, "url": "https://standardebooks.org/ebooks/ralph-waldo-emerson/essays/text/self-reliance",
              "title": "Self-Reliance", "author": "Ralph Waldo Emerson",
              "site_name": "standardebooks.org", "domain": "standardebooks.org",
              "excerpt": "An essay from 1841.", "word_count": 11000, "reading_time": 44,
              "lead_image_url": "https://texthyper.example/lead.jpg", "favicon_url": null,
              "status": "ready", "error_message": null, "liked": false, "liked_at": null,
              "archived": false, "archived_at": null, "folder_id": 7, "tags": ["management"],
              "starter": true, "highlights_count": 2,
              "progress": { "fraction": 0.4, "position": 120, "updated_at": "2026-10-25T10:00:00.000Z" },
              "saved_at": "2026-10-24T09:12:00.000Z", "published_at": "2016-10-24T00:00:00.000Z",
              "revision": 10, "created_at": "2026-10-24T09:12:00.000Z", "updated_at": "2026-10-25T10:00:00.000Z"
            }
        """.trimIndent()
        val article = ApiJson.decodeFromString<ArticleDto>(json)
        assertEquals("42", article.id)
        assertEquals("7", article.folderId)
        assertEquals(44, article.readingTime)
        assertEquals("https://texthyper.example/lead.jpg", article.leadImageUrl)
        assertTrue(article.starter)
        assertEquals(2, article.highlightsCount)
        assertEquals(120, article.progress?.position)
        assertEquals(Instant.parse("2026-10-24T09:12:00Z"), article.savedAt)
        assertEquals(10, article.revision)
    }

    @Test
    fun pendingArticleWithEmptyTitleShowsItsAddress() {
        val article = ApiJson.decodeFromString<ArticleDto>("""{ "id": 1, "url": "https://example.com/posts/hello", "title": "", "status": "pending" }""")
        assertEquals("example.com/posts/hello", article.displayTitle)
    }

    @Test
    fun decodesSyncWithIntegerCursorAndTombstones() {
        val json = """
            { "articles": [], "highlights": [], "folders": [], "tags": [{ "id": 3, "name": "ai", "article_count": 2, "revision": 4 }],
              "deletions": [{ "record_type": "article", "record_id": 42, "revision": 130, "deleted_at": "2026-10-25T10:00:00Z" }],
              "cursor": 131, "has_more": true }
        """.trimIndent()
        val sync = ApiJson.decodeFromString<SyncResponse>(json)
        assertEquals(131L, sync.cursor)
        assertTrue(sync.hasMore)
        assertEquals(Tombstone("article", "42", 130), sync.deletions.single())
        assertEquals("ai", sync.tags.single().name)
    }

    @Test
    fun decodesHighlightWithOnlyAnExactQuote() {
        val highlight = ApiJson.decodeFromString<HighlightDto>("""{ "id": 7, "article_id": 42, "quote": { "exact": "Hello" }, "position": null }""")
        assertEquals("Hello", highlight.quote.exact)
        assertEquals("", highlight.quote.prefix)
        assertEquals("yellow", highlight.color)
    }

    @Test
    fun patchSendsOnlyChangedFieldsAndAnExplicitFolderClear() {
        val body = ArticlePatch(archived = true, folder = FolderChange.Clear).toRequestBody()
        assertEquals(setOf("archived", "folder_id"), body.keys)
        assertEquals("null", body["folder_id"].toString())

        val move = ArticlePatch(folder = FolderChange.MoveTo("12")).toRequestBody()
        assertEquals("12", move["folder_id"].toString())
    }

    @Test
    fun progressPatchCarriesItsTimestamp() {
        val at = Instant.parse("2026-10-25T10:00:00Z")
        val body = ArticlePatch(progress = ProgressDto(0.5, 300, at)).toRequestBody()
        val progress = body.getValue("progress").jsonObject
        assertEquals("2026-10-25T10:00:00Z", progress.getValue("updated_at").jsonPrimitive.content)
        assertEquals("300", progress.getValue("position").toString())
    }

    @Test
    fun laterPatchesOverrideEarlierOnesFieldByField() {
        val merged = ArticlePatch(liked = true, archived = true).merging(ArticlePatch(archived = false, title = "New"))
        assertEquals(true, merged.liked)
        assertEquals(false, merged.archived)
        assertEquals("New", merged.title)
        assertNull(merged.folder)
        assertFalse(merged.isEmpty)
    }
}
