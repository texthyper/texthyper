package com.texthyper.app.ui.reader

import com.texthyper.app.data.Article
import kotlinx.serialization.json.JsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ReaderPageTest {
    // A hyphenated line break makes Chromium misplace the selection handles (TXT-191).
    @Test
    fun `the article is never hyphenated`() {
        val article = ReaderPage.STYLESHEET.lines().single { it.trimStart().startsWith("article {") }
        assertTrue(article, article.contains("hyphens: none"))
        assertFalse(ReaderPage.STYLESHEET.contains("hyphens: auto"))
    }

    private fun article(url: String, leadImageUrl: String? = null) =
        Article(id = "1", url = url, title = "A video", leadImageUrl = leadImageUrl, savedAt = 0, createdAt = 0, updatedAt = 0)

    @Test
    fun `a YouTube video sits above the article, outside where highlights are anchored`() {
        val html = ReaderPage.html(article("https://youtu.be/dQw4w9WgXcQ"), "<p>The description.</p>", JsonObject(emptyMap()))
        val video = html.indexOf("<a class=\"th-video\" href=\"https://www.youtube.com/watch?v=dQw4w9WgXcQ\"")
        assertTrue(video > html.indexOf("</header>"))
        assertTrue(video < html.indexOf("<article id=\"article\">"))
        assertTrue(html.contains("<img src=\"images/"))
    }

    @Test
    fun `the video's thumbnail is the lead image, else YouTube's, and is kept offline like the article's images`() {
        val lead = ReaderPage.video(article("https://www.youtube.com/watch?v=dQw4w9WgXcQ", "https://example.com/thumb.jpg"))
        assertEquals(listOf("https://example.com/thumb.jpg"), ReaderPage.imageSources(lead).values.toList())
        val fallback = ReaderPage.video(article("https://www.youtube.com/shorts/dQw4w9WgXcQ"))
        assertEquals(listOf("https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg"), ReaderPage.imageSources(fallback).values.toList())
    }

    @Test
    fun `other pages have no video`() {
        assertEquals("", ReaderPage.video(article("https://www.youtube.com/@mkbhd")))
        assertFalse(ReaderPage.html(article("https://example.com/post"), "<p>Text.</p>", JsonObject(emptyMap())).contains("th-video\""))
    }

    // The server's sanitizer keeps titles, and text after a tag may hold quotes.
    @Test
    fun `text that looks like a srcset stays text`() {
        val html = """<p><abbr title="x srcset=">Read"y" autofocus onfocus=run() z=</abbr></p>"""
        assertEquals(html, ReaderPage.rewriteImages(html))
    }
}
