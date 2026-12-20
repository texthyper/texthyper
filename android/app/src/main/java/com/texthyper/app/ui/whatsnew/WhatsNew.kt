package com.texthyper.app.ui.whatsnew

import android.content.Context
import androidx.core.content.edit
import androidx.annotation.RawRes
import com.texthyper.app.BuildConfig
import com.texthyper.app.R

/**
 * The What's New screen for a major update, followed by a page asking for a
 * review. "Major" is chosen by hand a few times a year: point [release] at the
 * new version and describe it. Every other version leaves it alone.
 */
object WhatsNew {
    val release = Release(
        version = "0.3.2",
        title = "Highlighting, made easier",
        items = listOf(
            Item(
                video = R.raw.whatsnew_double_tap,
                title = "Double-tap a paragraph",
                text = "Highlights the whole paragraph or list item at once.",
            ),
            Item(
                video = R.raw.whatsnew_select,
                title = "Selections follow your finger",
                text = "Dragging a handle no longer jumps to the end of the paragraph.",
            ),
        ),
    )

    /**
     * What readers have told us, shown on the review page. Only real quotes
     * from reviews or emails, with the reader's name as they gave it.
     */
    val quotes: List<Quote> = listOf(
        Quote("I really love this app! It's thoughtfully designed, easy to use, and genuinely useful.", "App Store review"),
    )

    /** After someone taps Rate, the review page stays away this long. What's New still shows. */
    const val REVIEW_COOLDOWN_MILLIS = 180L * 24 * 60 * 60 * 1000

    data class Release(val version: String, val title: String, val items: List<Item>)

    /** [video] is a short muted clip of the feature. */
    data class Item(@RawRes val video: Int, val title: String, val text: String)

    data class Quote(val text: String, val name: String)

    /** Whether this launch shows What's New: the app is at or past the release, and this device hasn't shown it yet. */
    fun isDue(release: String, appVersion: String, seenVersion: String?): Boolean =
        compareVersions(appVersion, release) >= 0 && (seenVersion == null || compareVersions(seenVersion, release) < 0)

    /** Whether the review page follows What's New. */
    fun asksForReview(lastRatedAt: Long?, now: Long = System.currentTimeMillis()): Boolean =
        lastRatedAt == null || now - lastRatedAt >= REVIEW_COOLDOWN_MILLIS

    /**
     * Play shows its review card only so often and doesn't say when it didn't.
     * As on iOS, Rate asks for it at most three times a year; past that it
     * opens the app's Play Store page.
     */
    const val SYSTEM_REVIEWS_PER_YEAR = 3

    fun usesSystemReview(requestedAt: List<Long>, now: Long = System.currentTimeMillis()): Boolean =
        requestedAt.count { now - it < YEAR_MILLIS } < SYSTEM_REVIEWS_PER_YEAR

    const val YEAR_MILLIS = 365L * 24 * 60 * 60 * 1000

    /** "0.10" is after "0.9". */
    fun compareVersions(a: String, b: String): Int {
        val left = a.split(".").map { it.toIntOrNull() ?: 0 }
        val right = b.split(".").map { it.toIntOrNull() ?: 0 }
        for (i in 0 until maxOf(left.size, right.size)) {
            val diff = left.getOrElse(i) { 0 }.compareTo(right.getOrElse(i) { 0 })
            if (diff != 0) return diff
        }
        return 0
    }
}

/** What this device has shown of [WhatsNew], kept across launches. */
class WhatsNewStore(context: Context) {
    private val prefs = context.getSharedPreferences("whats_new", Context.MODE_PRIVATE)

    var seenVersion: String?
        get() = prefs.getString("seen_version", null)
        set(value) = prefs.edit { putString("seen_version", value) }

    var reviewRatedAt: Long?
        get() = prefs.getLong("review_rated_at", 0).takeIf { it > 0 }
        set(value) = prefs.edit { putLong("review_rated_at", value ?: 0) }

    /** When Rate asked for Play's review card, within the last year. */
    var reviewRequestedAt: List<Long>
        get() = prefs.getString("review_requested_at", "").orEmpty().split(",").mapNotNull { it.toLongOrNull() }
        set(value) = prefs.edit { putString("review_requested_at", value.joinToString(",")) }

    /**
     * Called once per launch. Only someone already signed in sees What's New:
     * a new reader has nothing to compare with, so their first launch counts
     * as seen. Returns whether to show it, and marks it seen if so.
     */
    fun takeIfDue(signedIn: Boolean, appVersion: String = BuildConfig.VERSION_NAME): Boolean {
        val release = WhatsNew.release.version
        if (!signedIn) {
            seenVersion = release
            return false
        }
        if (!WhatsNew.isDue(release, appVersion, seenVersion)) return false
        seenVersion = release
        return true
    }
}
