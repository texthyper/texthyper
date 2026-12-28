package com.texthyper.app.api

import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import okhttp3.OkHttpClient
import okhttp3.ResponseBody.Companion.asResponseBody
import okio.Buffer
import okio.ForwardingSource
import okio.buffer
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test

class HttpApiClientTest {
    private val server = MockWebServer()
    private var token: String? = "th_abc"
    private lateinit var client: HttpApiClient

    @Before
    fun setUp() {
        server.start()
        client = HttpApiClient(serverUrl = { server.url("/").toString() }, token = { token })
    }

    @After
    fun tearDown() = server.close()

    @Test
    fun signInSendsTheCodeAndNamesTheAndroidPlatform() = runTest {
        server.enqueue(MockResponse.Builder().code(201).body("""{ "token": "th_new", "user": { "id": 1, "email_address": "a@b.c" } }""").build())
        assertEquals("th_new", client.signIn("a@b.c", "123456", "Pixel 9"))
        val request = server.takeRequest()
        assertEquals("/api/v1/tokens", request.url.encodedPath)
        assertNull(request.headers["Authorization"])
        val body = Json.parseToJsonElement(request.body!!.utf8()).jsonObject
        assertEquals("android", body.getValue("platform").jsonPrimitive.content)
        assertEquals("123456", body.getValue("code").jsonPrimitive.content)
        assertTrue(request.headers["User-Agent"]!!.startsWith("Texthyper/"))
        assertEquals("Pixel 9", body.getValue("device_name").jsonPrimitive.content)
    }

    @Test
    fun theFoundingOfferNeedsNoToken() = runTest {
        server.enqueue(MockResponse.Builder().body("""{ "open": true, "limit": 1000 }""").build())
        assertEquals(FoundingOffer(open = true, limit = 1000), client.foundingOffer())
        val request = server.takeRequest()
        assertEquals("/api/v1/founding_offer", request.url.encodedPath)
        assertNull(request.headers["Authorization"])
    }

    @Test
    fun aDownServerIsOnlyOfflineWhenTheDeviceIs() = runTest {
        val url = server.url("/").toString()
        server.close()
        for ((online, expected) in listOf(true to ApiError.Unreachable("${server.hostName}:${server.port}"), false to ApiError.Offline)) {
            val client = HttpApiClient(serverUrl = { url }, token = { token }, isOnline = { online })
            try {
                client.sync(since = 0)
                fail()
            } catch (e: ApiError) {
                assertEquals(expected, e)
            }
        }
    }

    @Test
    fun aWrongCodeIsNotADeadSession() = runTest {
        server.enqueue(MockResponse.Builder().code(401).body("""{ "error": "That code didn't work" }""").build())
        try {
            client.signIn("a@b.c", "000000", "Pixel")
            fail()
        } catch (e: ApiError.Http) {
            assertEquals(401, e.status)
        }
    }

    @Test
    fun authenticatedCallsCarryTheBearerToken() = runTest {
        server.enqueue(MockResponse.Builder().body("""{ "cursor": 5, "has_more": false }""").build())
        val sync = client.sync(since = 3)
        assertEquals(5L, sync.cursor)
        val request = server.takeRequest()
        assertEquals("Bearer th_abc", request.headers["Authorization"])
        assertEquals("3", request.url.queryParameter("since"))
    }

    @Test
    fun searchAsksTheServerForWordsStartingWithTheLastOne() = runTest {
        server.enqueue(MockResponse.Builder().body("""{ "articles": [{ "id": 7, "url": "https://example.com/a", "snippet": "<mark>Walk</mark>ing" }], "next_cursor": null }""").build())
        assertEquals(listOf("7"), client.search("on walk").map { it.id })
        val request = server.takeRequest()
        assertEquals("/api/v1/search", request.url.encodedPath)
        assertEquals("on walk", request.url.queryParameter("q"))
        assertEquals("true", request.url.queryParameter("prefix"))
        assertEquals("200", request.url.queryParameter("limit"))
    }

    @Test
    fun errorsMapToTransientOrPermanent() = runTest {
        server.enqueue(MockResponse.Builder().code(422).body("""{ "errors": ["Url is not a valid URL"] }""").build())
        try {
            client.saveArticle(SaveArticleInput(url = "nope"))
            fail()
        } catch (e: ApiError.Http) {
            assertEquals("Url is not a valid URL", e.message)
            assertTrue(!e.isTransient)
        }
        server.enqueue(MockResponse.Builder().code(503).build())
        try {
            client.article("1")
            fail()
        } catch (e: ApiError.Http) {
            assertTrue(e.isTransient)
        }
    }

    @Test
    fun aReportUsesTheServersProblemNames() = runTest {
        server.enqueue(MockResponse.Builder().code(201).build())
        client.reportArticle("7", ArticleReportInput(ArticleReportInput.Problem.MissingText, appVersion = "0.2.0"))
        val request = server.takeRequest()
        assertEquals("POST", request.method)
        assertEquals("/api/v1/articles/7/reports", request.url.encodedPath)
        val body = Json.parseToJsonElement(request.body!!.utf8()).jsonObject
        assertEquals("missing_text", body.getValue("problem").jsonPrimitive.content)
        assertEquals("0.2.0", body.getValue("app_version").jsonPrimitive.content)
        assertTrue("comment" !in body)
    }

    @Test
    fun noTokenMeansNotSignedIn() = runTest {
        token = null
        try {
            client.sync(null)
            fail()
        } catch (e: ApiError) {
            assertEquals(ApiError.NotSignedIn, e)
        }
    }

    // A page can name any address as an image, the API's own included.
    @Test
    fun imageDownloadsCarryNoToken() = runTest {
        server.enqueue(MockResponse.Builder().body("image").build())
        assertEquals("image", client.download(server.url("/api/v1/sync").toString()).decodeToString())
        assertNull(server.takeRequest().headers["Authorization"])
    }

    /** Android closes the app when a reply is read on the main thread, as pull to refresh did. */
    @Test
    fun repliesAreReadOffTheCallersThread() = runBlocking {
        val readers = mutableSetOf<Thread>()
        val http = OkHttpClient.Builder().addInterceptor { chain ->
            val response = chain.proceed(chain.request())
            val source = object : ForwardingSource(response.body.source()) {
                override fun read(sink: Buffer, byteCount: Long): Long {
                    readers += Thread.currentThread()
                    return super.read(sink, byteCount)
                }
            }
            response.newBuilder().body(source.buffer().asResponseBody(response.body.contentType())).build()
        }.build()
        val client = HttpApiClient({ server.url("/").toString() }, { "token" }, http)

        server.enqueue(MockResponse.Builder().body("""{"articles": [], "cursor": 1}""").build())
        client.sync(null)
        server.enqueue(MockResponse.Builder().body("image").build())
        client.download(server.url("/image.png").toString())
        server.enqueue(MockResponse.Builder().code(422).body("{}").build())
        runCatching { client.sync(null) }

        assertTrue(readers.isNotEmpty())
        assertFalse(Thread.currentThread() in readers)
    }
}
