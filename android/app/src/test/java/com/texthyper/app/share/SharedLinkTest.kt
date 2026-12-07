package com.texthyper.app.share

import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class SharedLinkTest {
    private fun send(text: String?, subject: String? = null) = Intent(Intent.ACTION_SEND).apply {
        type = "text/plain"
        text?.let { putExtra(Intent.EXTRA_TEXT, it) }
        subject?.let { putExtra(Intent.EXTRA_SUBJECT, it) }
    }

    @Test
    fun takesTheUrlAndTitleFromABrowserShare() {
        assertEquals(
            SharedLink("https://example.com/a?b=1", "A page"),
            SharedLink.from(send("https://example.com/a?b=1", subject = "A page")),
        )
    }

    @Test
    fun findsTheUrlInsideSharedText() {
        assertEquals(
            "https://example.com/post",
            SharedLink.from(send("Worth reading (https://example.com/post).\nvia someone"))?.url,
        )
    }

    @Test
    fun ignoresASubjectThatIsJustTheUrl() {
        assertNull(SharedLink.from(send("https://example.com", subject = "https://example.com"))?.title)
    }

    @Test
    fun nothingToSaveWithoutAUrl() {
        assertNull(SharedLink.from(send("just some words")))
        assertNull(SharedLink.from(send(null)))
        assertNull(SharedLink.from(Intent(Intent.ACTION_VIEW)))
    }
}
