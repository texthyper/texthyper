package com.texthyper.app.ui.reader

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
}
