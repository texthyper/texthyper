package com.texthyper.app.data

import java.net.URI
import java.net.URLDecoder

/**
 * A saved YouTube link. Its article is the video's description; the reader
 * shows the video above it and opens it in YouTube.
 *
 * Reads the same video IDs from the same addresses as the server
 * (`Article::YoutubeVideo.id_for` in app/models/article/youtube_video.rb)
 * and the iOS app (`YouTubeVideo.swift`). Change all three together.
 */
data class YouTubeVideo(val id: String) {
    val watchUrl: String get() = "https://www.youtube.com/watch?v=$id"

    /** YouTube's own thumbnail, for when the article has none or it doesn't load. */
    val youTubeThumbnailUrl: String get() = "https://i.ytimg.com/vi/$id/hqdefault.jpg"

    /** The article's lead image when it has one, else YouTube's own. */
    fun thumbnailUrl(leadImage: String?): String =
        leadImage?.takeIf { it.startsWith("http://", ignoreCase = true) || it.startsWith("https://", ignoreCase = true) }
            ?: youTubeThumbnailUrl

    companion object {
        private val HOSTS = setOf(
            "youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com",
            "youtube-nocookie.com", "www.youtube-nocookie.com",
        )
        private const val SHORT_HOST = "youtu.be"
        private val VIDEO_ID = Regex("^[A-Za-z0-9_-]{11}$")
        private val PATH_ID = Regex("^/(?:shorts|live|embed|v)/([A-Za-z0-9_-]{11})(?:/|$)")

        /** The video an article's address points at, or null for anything else (a channel page, a playlist, another site). */
        fun from(url: String?): YouTubeVideo? {
            val uri = runCatching { URI(url ?: return null) }.getOrNull() ?: return null
            if (uri.scheme?.lowercase() !in setOf("http", "https")) return null
            val host = uri.host?.lowercase() ?: return null
            val path = uri.rawPath.orEmpty()
            val id = when {
                host == SHORT_HOST -> path.split("/").getOrNull(1)
                host in HOSTS && path == "/watch" -> queryValue(uri.rawQuery, "v")
                host in HOSTS -> PATH_ID.find(path)?.groupValues?.get(1)
                else -> null
            }
            return id?.takeIf { VIDEO_ID.matches(it) }?.let(::YouTubeVideo)
        }

        // The last `v`, as Ruby's `decode_www_form(...).to_h` takes it.
        private fun queryValue(query: String?, name: String): String? =
            query.orEmpty().split("&").mapNotNull { pair ->
                val key = pair.substringBefore("=")
                if (key == name) runCatching { URLDecoder.decode(pair.substringAfter("=", ""), "UTF-8") }.getOrNull() else null
            }.lastOrNull()
    }
}
