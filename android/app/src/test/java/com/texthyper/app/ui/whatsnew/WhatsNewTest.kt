package com.texthyper.app.ui.whatsnew

import android.net.Uri
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class WhatsNewTest {
    private val store = WhatsNewStore(ApplicationProvider.getApplicationContext())

    @Test
    fun `due once the app reaches the release`() {
        assertFalse(WhatsNew.isDue("0.3.2", appVersion = "0.3.1", seenVersion = null))
        assertTrue(WhatsNew.isDue("0.3.2", appVersion = "0.3.2", seenVersion = null))
        assertTrue(WhatsNew.isDue("0.10", appVersion = "0.10", seenVersion = "0.9"))
        assertFalse(WhatsNew.isDue("0.3.2", appVersion = "0.3.3", seenVersion = "0.3.2"))
    }

    @Test
    fun `shows once to someone signed in, never to a new reader`() {
        assertFalse(store.takeIfDue(signedIn = false, appVersion = WhatsNew.release.version))
        assertFalse(store.takeIfDue(signedIn = true, appVersion = WhatsNew.release.version))

        store.seenVersion = null
        assertTrue(store.takeIfDue(signedIn = true, appVersion = WhatsNew.release.version))
        assertFalse(store.takeIfDue(signedIn = true, appVersion = WhatsNew.release.version))
    }

    @Test
    fun `review waits out the cooldown after rating`() {
        val now = 1_800_000_000_000L
        assertTrue(WhatsNew.asksForReview(lastRatedAt = null, now = now))
        assertFalse(WhatsNew.asksForReview(lastRatedAt = now - 30L * 24 * 60 * 60 * 1000, now = now))
        assertTrue(WhatsNew.asksForReview(lastRatedAt = now - WhatsNew.REVIEW_COOLDOWN_MILLIS, now = now))
    }

    @Test
    fun `review card three times a year, then the Play Store`() {
        val now = 1_800_000_000_000L
        val day = 24L * 60 * 60 * 1000
        assertTrue(WhatsNew.usesSystemReview(emptyList(), now))
        assertTrue(WhatsNew.usesSystemReview(listOf(now, now - 10 * day), now))
        assertFalse(WhatsNew.usesSystemReview(listOf(now, now - 10 * day, now - 200 * day), now))
        assertTrue(WhatsNew.usesSystemReview(listOf(now, now - 10 * day, now - 400 * day), now))
    }

    @Test
    fun `remembers when it asked for the review card`() {
        store.reviewRequestedAt = listOf(1L, 2L)
        assertEquals(listOf(1L, 2L), store.reviewRequestedAt)
    }

    @Test
    fun `feedback email carries the version and device`() {
        val uri = Feedback.emailUri(version = "0.3.2 (5)", device = "Google Pixel 9, Android 16")
        assertEquals("mailto", uri.scheme)
        val text = Uri.decode(uri.toString())
        assertTrue(text.startsWith("mailto:hello@texthyper.com?subject=Texthyper feedback&body="))
        assertTrue(text.endsWith("Texthyper 0.3.2 (5)\nGoogle Pixel 9, Android 16"))
    }
}
