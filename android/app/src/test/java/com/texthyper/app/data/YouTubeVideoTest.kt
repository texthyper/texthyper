package com.texthyper.app.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class YouTubeVideoTest {
    private fun id(url: String?) = YouTubeVideo.from(url)?.id

    @Test
    fun `reads the id from every video address`() {
        assertEquals("dQw4w9WgXcQ", id("https://www.youtube.com/watch?v=dQw4w9WgXcQ"))
        assertEquals("dQw4w9WgXcQ", id("http://youtube.com/watch?feature=share&v=dQw4w9WgXcQ&t=42"))
        assertEquals("dQw4w9WgXcQ", id("https://m.youtube.com/watch?v=dQw4w9WgXcQ"))
        assertEquals("dQw4w9WgXcQ", id("https://music.youtube.com/watch?v=dQw4w9WgXcQ&list=RD"))
        assertEquals("dQw4w9WgXcQ", id("https://WWW.YouTube.com/watch?v=dQw4w9WgXcQ"))
        assertEquals("dQw4w9WgXcQ", id("https://youtu.be/dQw4w9WgXcQ"))
        assertEquals("dQw4w9WgXcQ", id("https://youtu.be/dQw4w9WgXcQ?si=abc&t=10"))
        assertEquals("dQw4w9WgXcQ", id("https://www.youtube.com/shorts/dQw4w9WgXcQ"))
        assertEquals("dQw4w9WgXcQ", id("https://www.youtube.com/live/dQw4w9WgXcQ?si=x"))
        assertEquals("dQw4w9WgXcQ", id("https://www.youtube.com/embed/dQw4w9WgXcQ/"))
        assertEquals("dQw4w9WgXcQ", id("https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ"))
        assertEquals("a_b-c_d-e_1", id("https://youtube.com/v/a_b-c_d-e_1"))
    }

    @Test
    fun `takes the last v, as the server does`() {
        assertEquals("BBBBBBBBBBB", id("https://www.youtube.com/watch?v=AAAAAAAAAAA&v=BBBBBBBBBBB"))
    }

    @Test
    fun `anything else is not a video`() {
        assertNull(id("https://www.youtube.com/@mkbhd"))
        assertNull(id("https://www.youtube.com/channel/UC1234567890"))
        assertNull(id("https://www.youtube.com/playlist?list=PL123"))
        assertNull(id("https://www.youtube.com/watch?list=PL123"))
        assertNull(id("https://www.youtube.com/watch/dQw4w9WgXcQ"))
        assertNull(id("https://www.youtube.com/watch?v=short"))
        assertNull(id("https://www.youtube.com/watch?v=dQw4w9WgXcQx"))
        assertNull(id("https://www.youtube.com/shorts/dQw4w9WgXcQx"))
        assertNull(id("https://www.youtube.com/user/shorts/dQw4w9WgXcQ"))
        assertNull(id("https://youtu.be/"))
        assertNull(id("https://notyoutube.com/watch?v=dQw4w9WgXcQ"))
        assertNull(id("https://vimeo.com/dQw4w9WgXcQ"))
        assertNull(id("ftp://youtube.com/watch?v=dQw4w9WgXcQ"))
        assertNull(id("youtube.com/watch?v=dQw4w9WgXcQ"))
        assertNull(id("not a url"))
        assertNull(id(""))
        assertNull(id(null))
    }

    @Test
    fun `the thumbnail is the lead image, else YouTube's`() {
        val video = YouTubeVideo("dQw4w9WgXcQ")
        assertEquals("https://example.com/lead.jpg", video.thumbnailUrl("https://example.com/lead.jpg"))
        assertEquals("https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg", video.thumbnailUrl(null))
        assertEquals("https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg", video.thumbnailUrl(""))
        assertEquals("https://www.youtube.com/watch?v=dQw4w9WgXcQ", video.watchUrl)
    }
}
