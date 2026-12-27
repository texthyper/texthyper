package com.texthyper.app.api

import java.net.URI
import java.time.Instant
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.encodeToJsonElement
import kotlinx.serialization.json.put

// Wire types for /api/v1 as documented in docs/openapi.yml.

@Serializable
data class ArticleDto(
    @Serializable(FlexibleIdSerializer::class) val id: String,
    val url: String,
    val title: String? = null,
    val author: String? = null,
    @SerialName("site_name") val siteName: String? = null,
    val excerpt: String? = null,
    @SerialName("lead_image_url") val leadImageUrl: String? = null,
    @SerialName("favicon_url") val faviconUrl: String? = null,
    @SerialName("published_at") @Serializable(InstantSerializer::class) val publishedAt: Instant? = null,
    @SerialName("word_count") val wordCount: Int? = null,
    @SerialName("reading_time") val readingTime: Int? = null,
    val status: String = "ready",
    @SerialName("error_message") val errorMessage: String? = null,
    @SerialName("failure_reason") val failureReason: String? = null,
    val liked: Boolean = false,
    val archived: Boolean = false,
    @SerialName("folder_id") @Serializable(FlexibleIdSerializer::class) val folderId: String? = null,
    val tags: List<String> = emptyList(),
    /** One of the articles every account starts with, not one someone saved. */
    val starter: Boolean = false,
    @SerialName("highlights_count") val highlightsCount: Int? = null,
    val progress: ProgressDto? = null,
    @SerialName("saved_at") @Serializable(InstantSerializer::class) val savedAt: Instant? = null,
    @SerialName("created_at") @Serializable(InstantSerializer::class) val createdAt: Instant? = null,
    @SerialName("updated_at") @Serializable(InstantSerializer::class) val updatedAt: Instant? = null,
    val revision: Long = 0,
    @SerialName("content_html") val contentHtml: String? = null,
    @SerialName("content_version") val contentVersion: String? = null,
    val highlights: List<HighlightDto>? = null,
) {
    /** Pending articles come with an empty title until extraction finishes. */
    val displayTitle: String get() = title?.takeIf { it.isNotBlank() } ?: placeholderTitle(url)

    companion object {
        /** `example.com/path` while the server has no title yet. */
        fun placeholderTitle(url: String): String {
            val uri = runCatching { URI(url) }.getOrNull() ?: return url
            val host = uri.host ?: return url
            val path = uri.path.orEmpty().trim('/')
            return if (path.isEmpty()) host else "$host/$path"
        }
    }
}

@Serializable
data class ProgressDto(
    val fraction: Double = 0.0,
    val position: Int? = null,
    @SerialName("updated_at") @Serializable(InstantSerializer::class) val updatedAt: Instant? = null,
)

@Serializable
data class QuoteSelector(val exact: String = "", val prefix: String = "", val suffix: String = "")

@Serializable
data class PositionSelector(val start: Int = 0, val end: Int = 0)

@Serializable
data class HighlightDto(
    @Serializable(FlexibleIdSerializer::class) val id: String,
    @SerialName("article_id") @Serializable(FlexibleIdSerializer::class) val articleId: String,
    val quote: QuoteSelector = QuoteSelector(),
    val position: PositionSelector = PositionSelector(),
    @SerialName("content_version") val contentVersion: String? = null,
    val color: String = "yellow",
    val comment: String? = null,
    val revision: Long = 0,
    @SerialName("created_at") @Serializable(InstantSerializer::class) val createdAt: Instant? = null,
    @SerialName("updated_at") @Serializable(InstantSerializer::class) val updatedAt: Instant? = null,
)

/** What the client sends when creating or editing a highlight. */
@Serializable
data class HighlightInput(
    val quote: QuoteSelector,
    val position: PositionSelector,
    @SerialName("content_version") val contentVersion: String,
    val color: String = "yellow",
    val comment: String? = null,
)

@Serializable
data class FolderDto(
    @Serializable(FlexibleIdSerializer::class) val id: String,
    val name: String,
    val position: Int? = null,
    @SerialName("article_count") val articleCount: Int? = null,
    val revision: Long = 0,
)

@Serializable
data class TagDto(
    val name: String,
    @SerialName("article_count") val articleCount: Int? = null,
    val revision: Long = 0,
)

@Serializable
data class Tombstone(
    @SerialName("record_type") val type: String,
    @SerialName("record_id") @Serializable(FlexibleIdSerializer::class) val id: String,
    val revision: Long = 0,
)

/** `GET /api/v1/sync?since=<cursor>` */
@Serializable
data class SyncResponse(
    @Serializable(CursorSerializer::class) val cursor: Long,
    @SerialName("has_more") val hasMore: Boolean = false,
    val articles: List<ArticleDto> = emptyList(),
    val highlights: List<HighlightDto> = emptyList(),
    val folders: List<FolderDto> = emptyList(),
    val tags: List<TagDto> = emptyList(),
    val deletions: List<Tombstone> = emptyList(),
)

/** `GET /api/v1/search?q=<words>` */
@Serializable
data class SearchResponse(val articles: List<ArticleDto> = emptyList())

@Serializable
data class SaveArticleInput(
    val url: String,
    val html: String? = null,
    val title: String? = null,
    @SerialName("folder_id") @Serializable(FlexibleIdSerializer::class) val folderId: String? = null,
    val tags: List<String>? = null,
    val archived: Boolean? = null,
)

/** What the What's New or review screen did, counted on the server. */
@Serializable
data class PromptEvent(
    val prompt: Prompt,
    val name: Name,
    @SerialName("app_version") val appVersion: String? = null,
) {
    @Serializable
    enum class Prompt {
        @SerialName("whats_new") WhatsNew,
        @SerialName("review") Review,
    }

    @Serializable
    enum class Name {
        @SerialName("shown") Shown,
        @SerialName("requested") Requested,
        @SerialName("rated") Rated,
        @SerialName("feedback") Feedback,
    }
}

/** A reader telling the server an article came out wrong, so its site's extraction can be fixed. */
@Serializable
data class ArticleReportInput(
    val problem: Problem,
    val comment: String? = null,
    @SerialName("app_version") val appVersion: String? = null,
) {
    @Serializable
    enum class Problem(val title: String) {
        @SerialName("formatting") Formatting("Formatting looks wrong"),
        @SerialName("images") Images("Images are missing or broken"),
        @SerialName("missing_text") MissingText("Text is missing or cut off"),
        @SerialName("wrong_page") WrongPage("Not the article (paywall, login or cookie notice)"),
        @SerialName("other") Other("Something else"),
    }
}

/**
 * A change to an article. Null fields are left alone, except [folderId],
 * where [FolderChange.Clear] moves the article back to Home.
 */
@Serializable
data class ArticlePatch(
    val title: String? = null,
    val liked: Boolean? = null,
    val archived: Boolean? = null,
    val folder: FolderChange? = null,
    val tags: List<String>? = null,
    val progress: ProgressDto? = null,
) {
    val isEmpty: Boolean
        get() = title == null && liked == null && archived == null && folder == null && tags == null && progress == null

    /** Later edits to the same article override earlier ones field by field. */
    fun merging(later: ArticlePatch) = ArticlePatch(
        title = later.title ?: title,
        liked = later.liked ?: liked,
        archived = later.archived ?: archived,
        folder = later.folder ?: folder,
        tags = later.tags ?: tags,
        progress = later.progress ?: progress,
    )

    /** The request body; `folder_id: null` has to be sent explicitly. */
    fun toRequestBody(): JsonObject = buildJsonObject {
        title?.let { put("title", it) }
        liked?.let { put("liked", it) }
        archived?.let { put("archived", it) }
        when (folder) {
            is FolderChange.MoveTo -> put("folder_id", folder.id.toLongOrNull()?.let(::JsonPrimitive) ?: JsonPrimitive(folder.id))
            FolderChange.Clear -> put("folder_id", JsonNull)
            null -> Unit
        }
        tags?.let { put("tags", ApiJson.encodeToJsonElement(it)) }
        progress?.let { put("progress", ApiJson.encodeToJsonElement(it)) }
    }
}

@Serializable
sealed interface FolderChange {
    @Serializable
    @SerialName("move")
    data class MoveTo(val id: String) : FolderChange

    @Serializable
    @SerialName("clear")
    data object Clear : FolderChange
}

/** The first accounts keep what's free today for good. */
@Serializable
data class FoundingOffer(val open: Boolean, val limit: Int)

@Serializable
data class TokenResponse(val token: String)

@Serializable
data class MeDto(
    @Serializable(FlexibleIdSerializer::class) val id: String,
    @SerialName("email_address") val emailAddress: String,
    val revision: Long = 0,
    val counts: Counts? = null,
) {
    @Serializable
    data class Counts(val unread: Int = 0, val liked: Int = 0, val archived: Int = 0, val highlights: Int = 0)
}

@Serializable
internal data class ErrorBody(val error: String? = null, val errors: List<String>? = null)
