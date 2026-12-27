package com.texthyper.app.api

import java.io.IOException
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.encodeToJsonElement
import kotlinx.serialization.json.put
import okhttp3.Call
import okhttp3.Callback
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response

/**
 * `/api/v1` over OkHttp. Reads the server URL and token on every call, so a
 * sign-in or a changed server applies without rebuilding the client.
 */
class HttpApiClient(
    private val serverUrl: () -> String?,
    private val token: () -> String?,
    private val http: OkHttpClient = defaultHttpClient,
    private val isOnline: () -> Boolean = { true },
) : ApiClient {

    override suspend fun foundingOffer(): FoundingOffer = decode(send("GET", "founding_offer", authenticated = false))

    override suspend fun requestLoginCode(email: String) {
        send("POST", "login_codes", buildJsonObject { put("email", email) }, authenticated = false)
    }

    override suspend fun signIn(email: String, code: String, deviceName: String): String {
        val body = buildJsonObject {
            put("email", email)
            put("code", code)
            put("device_name", deviceName)
            put("platform", "android")
        }
        return try {
            decode<TokenResponse>(send("POST", "tokens", body, authenticated = false)).token
        } catch (_: ApiError.Unauthorized) {
            // A 401 here is a wrong or expired code, not a dead session.
            throw ApiError.Http(401, "That code didn't work. Check it, or request a new one.")
        }
    }

    override suspend fun signOut() {
        send("DELETE", "tokens/current")
    }

    override suspend fun requestDeletionCode() {
        send("POST", "me/deletion_code")
    }

    override suspend fun deleteAccount(code: String) {
        send("DELETE", "me", buildJsonObject { put("code", code) })
    }

    override suspend fun sync(since: Long?): SyncResponse =
        decode(send("GET", "sync", query = listOfNotNull(since?.let { "since" to it.toString() }, "limit" to "200")))

    override suspend fun search(query: String): List<ArticleDto> =
        decode<SearchResponse>(send("GET", "search", query = listOf("q" to query, "prefix" to "true", "limit" to "200"))).articles

    override suspend fun article(id: String): ArticleDto = decode(send("GET", "articles/$id"))

    override suspend fun saveArticle(input: SaveArticleInput): ArticleDto =
        decode(send("POST", "articles", ApiJson.encodeToJsonElement(input)))

    override suspend fun updateArticle(id: String, patch: ArticlePatch): ArticleDto =
        decode(send("PATCH", "articles/$id", patch.toRequestBody()))

    override suspend fun deleteArticle(id: String) {
        send("DELETE", "articles/$id")
    }

    override suspend fun reportArticle(id: String, input: ArticleReportInput) {
        send("POST", "articles/$id/reports", ApiJson.encodeToJsonElement(input))
    }

    override suspend fun recordPromptEvent(event: PromptEvent) {
        send("POST", "prompt_events", ApiJson.encodeToJsonElement(event))
    }

    override suspend fun createHighlight(articleId: String, input: HighlightInput): HighlightDto =
        decode(send("POST", "articles/$articleId/highlights", ApiJson.encodeToJsonElement(input)))

    override suspend fun updateHighlight(id: String, input: HighlightInput): HighlightDto {
        // Only colour and comment can change; "" clears the comment.
        val body = buildJsonObject {
            put("color", input.color)
            put("comment", input.comment.orEmpty())
        }
        return decode(send("PATCH", "highlights/$id", body))
    }

    override suspend fun deleteHighlight(id: String) {
        send("DELETE", "highlights/$id")
    }

    override suspend fun createFolder(name: String): FolderDto =
        decode(send("POST", "folders", buildJsonObject { put("name", name) }))

    override suspend fun download(url: String): ByteArray = withContext(Dispatchers.IO) {
        val builder = Request.Builder().url(url)
        // Archived images live on our server; others are public.
        val base = baseUrl()
        val target = url.toHttpUrlOrNull()
        if (base != null && target != null && target.host == base.host) {
            token()?.let { builder.header("Authorization", "Bearer $it") }
        }
        execute(builder.build()).use { it.body.bytes() }
    }

    // Plumbing

    /** Off the caller's thread to the last byte: reading a reply on the main thread closes the app. */
    private suspend fun send(
        method: String,
        path: String,
        body: JsonElement? = null,
        query: List<Pair<String, String>> = emptyList(),
        authenticated: Boolean = true,
    ): String = withContext(Dispatchers.IO) {
        val base = baseUrl() ?: throw ApiError.InvalidServerUrl
        val url = base.newBuilder().addPathSegments("api/v1/$path").apply {
            query.forEach { (name, value) -> addQueryParameter(name, value) }
        }.build()
        val builder = Request.Builder().url(url).header("Accept", "application/json")
        if (authenticated) {
            val token = token() ?: throw ApiError.NotSignedIn
            builder.header("Authorization", "Bearer $token")
        }
        val requestBody = body?.toString()?.toRequestBody(jsonType)
        builder.method(method, requestBody ?: if (method == "POST" || method == "PATCH") "{}".toRequestBody(jsonType) else null)
        execute(builder.build()).use { it.body.string() }
    }

    private fun baseUrl(): HttpUrl? = serverUrl()?.trim()?.trimEnd('/')?.toHttpUrlOrNull()

    private suspend fun execute(request: Request): Response {
        val response = try {
            http.newCall(request).await()
        } catch (e: IOException) {
            throw if (isOnline()) ApiError.Unreachable(request.url.displayHost()) else ApiError.Offline
        }
        if (response.isSuccessful) return response
        val text = response.use { it.body.string() }
        throw when (response.code) {
            401 -> ApiError.Unauthorized
            404 -> ApiError.NotFound
            else -> ApiError.Http(response.code, errorMessage(text))
        }
    }

    private inline fun <reified T> decode(text: String): T = try {
        ApiJson.decodeFromString<T>(text)
    } catch (e: SerializationException) {
        throw ApiError.Decoding(e.message.orEmpty())
    } catch (e: IllegalArgumentException) {
        throw ApiError.Decoding(e.message.orEmpty())
    }

    private fun errorMessage(text: String): String? = runCatching {
        val body = ApiJson.decodeFromString<ErrorBody>(text)
        body.error ?: body.errors?.joinToString("\n")
    }.getOrNull()

    companion object {
        private val jsonType = "application/json".toMediaType()

        val defaultHttpClient: OkHttpClient get() = Http.client
    }
}

private fun HttpUrl.displayHost(): String =
    if (port == HttpUrl.defaultPort(scheme)) host else "$host:$port"

private suspend fun Call.await(): Response = suspendCancellableCoroutine { continuation ->
    continuation.invokeOnCancellation { cancel() }
    enqueue(object : Callback {
        override fun onResponse(call: Call, response: Response) = continuation.resume(response) { _, value, _ -> value.close() }
        override fun onFailure(call: Call, e: IOException) = continuation.resumeWithException(e)
    })
}
