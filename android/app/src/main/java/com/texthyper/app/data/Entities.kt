package com.texthyper.app.data

import androidx.room.ColumnInfo
import androidx.room.Entity
import androidx.room.Index
import androidx.room.PrimaryKey
import com.texthyper.app.api.ArticleDto
import com.texthyper.app.api.ArticlePatch
import com.texthyper.app.api.FolderChange
import com.texthyper.app.api.HighlightDto
import com.texthyper.app.api.HighlightInput
import com.texthyper.app.api.PositionSelector
import com.texthyper.app.api.QuoteSelector
import com.texthyper.app.api.SaveArticleInput
import java.net.URI
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.roundToInt

const val LOCAL_ID_PREFIX = "local-"

fun isLocalId(id: String) = id.startsWith(LOCAL_ID_PREFIX)

@Entity(tableName = "articles", indices = [Index("savedAt"), Index("folderId")])
data class Article(
    @PrimaryKey val id: String,
    val url: String,
    val title: String,
    val author: String? = null,
    val siteName: String? = null,
    val excerpt: String? = null,
    val leadImageUrl: String? = null,
    val publishedAt: Long? = null,
    val wordCount: Int? = null,
    val readingTime: Int? = null,
    val status: String = "ready",
    val errorMessage: String? = null,
    /** Why a failed save failed, in the server's words for a reader. */
    val failureReason: String? = null,
    val liked: Boolean = false,
    val archived: Boolean = false,
    val folderId: String? = null,
    val tags: List<String> = emptyList(),
    val progressFraction: Double = 0.0,
    val progressPosition: Int? = null,
    val progressUpdatedAt: Long? = null,
    val highlightCount: Int = 0,
    /** Digest of the HTML the server has; compared with [downloadedContentVersion]. */
    val contentVersion: String? = null,
    val downloadedContentVersion: String? = null,
    val imagesDownloaded: Boolean = false,
    val savedAt: Long,
    val createdAt: Long,
    val updatedAt: Long,
    val revision: Long = 0,
    /** One of the articles every account starts with, not one someone saved. */
    @ColumnInfo(defaultValue = "0") val isStarter: Boolean = false,
) {
    val isReady get() = status == "ready"
    val isPending get() = status == "pending"
    val isFailed get() = status == "failed"
    val hasContent get() = downloadedContentVersion != null
    val needsContentDownload get() = isReady && (downloadedContentVersion == null || downloadedContentVersion != contentVersion)

    val domain: String
        get() {
            siteName?.takeIf { it.isNotBlank() }?.let { return it }
            val host = runCatching { URI(url).host }.getOrNull() ?: return url
            return host.removePrefix("www.")
        }

    val readingMinutes: Int?
        get() = readingTime?.takeIf { it > 0 }
            ?: wordCount?.takeIf { it > 0 }?.let { max(1, ceil(it / 250.0).toInt()) }

    val minutesLeft: Int?
        get() {
            val total = readingMinutes ?: return null
            if (progressFraction <= 0) return total
            return max(1, (total * (1 - progressFraction)).roundToInt())
        }

    /** Fields the server owns; local download state is kept. */
    fun applying(dto: ArticleDto) = copy(
        url = dto.url,
        title = dto.displayTitle,
        author = dto.author,
        siteName = dto.siteName,
        excerpt = dto.excerpt,
        leadImageUrl = dto.leadImageUrl,
        publishedAt = dto.publishedAt?.toEpochMilli(),
        wordCount = dto.wordCount,
        readingTime = dto.readingTime,
        status = dto.status,
        errorMessage = dto.errorMessage,
        failureReason = dto.failureReason,
        liked = dto.liked,
        archived = dto.archived,
        folderId = dto.folderId,
        tags = dto.tags,
        progressFraction = dto.progress?.fraction ?: progressFraction,
        progressPosition = if (dto.progress != null) dto.progress.position else progressPosition,
        progressUpdatedAt = dto.progress?.updatedAt?.toEpochMilli() ?: progressUpdatedAt,
        highlightCount = dto.highlightsCount ?: dto.highlights?.size ?: highlightCount,
        contentVersion = dto.contentVersion ?: contentVersion,
        savedAt = dto.savedAt?.toEpochMilli() ?: savedAt,
        createdAt = dto.createdAt?.toEpochMilli() ?: createdAt,
        updatedAt = dto.updatedAt?.toEpochMilli() ?: updatedAt,
        revision = dto.revision,
        isStarter = dto.starter,
    )

    fun applying(patch: ArticlePatch) = copy(
        title = patch.title ?: title,
        liked = patch.liked ?: liked,
        archived = patch.archived ?: archived,
        folderId = when (val folder = patch.folder) {
            is FolderChange.MoveTo -> folder.id
            FolderChange.Clear -> null
            null -> folderId
        },
        tags = patch.tags ?: tags,
        progressFraction = patch.progress?.fraction ?: progressFraction,
        progressPosition = if (patch.progress != null) patch.progress.position else progressPosition,
        progressUpdatedAt = patch.progress?.updatedAt?.toEpochMilli() ?: progressUpdatedAt,
    )

    companion object {
        fun from(dto: ArticleDto): Article {
            val now = System.currentTimeMillis()
            val created = dto.createdAt?.toEpochMilli() ?: now
            return Article(
                id = dto.id,
                url = dto.url,
                title = dto.displayTitle,
                savedAt = dto.savedAt?.toEpochMilli() ?: created,
                createdAt = created,
                updatedAt = dto.updatedAt?.toEpochMilli() ?: created,
            ).applying(dto)
        }

        /** A placeholder for an article saved offline; replaced when the save uploads. */
        fun localSave(input: SaveArticleInput, localId: String): Article {
            val now = System.currentTimeMillis()
            return Article(
                id = localId,
                url = input.url,
                title = input.title ?: ArticleDto.placeholderTitle(input.url),
                siteName = runCatching { URI(input.url).host }.getOrNull(),
                status = "pending",
                archived = input.archived ?: false,
                folderId = input.folderId,
                tags = input.tags.orEmpty(),
                savedAt = now,
                createdAt = now,
                updatedAt = now,
            )
        }
    }
}

@Entity(tableName = "highlights", indices = [Index("articleId")])
data class Highlight(
    /** The server id, or a `local-` id until the highlight uploads. */
    @PrimaryKey val id: String,
    val articleId: String,
    val quoteExact: String,
    val quotePrefix: String,
    val quoteSuffix: String,
    val positionStart: Int,
    val positionEnd: Int,
    val contentVersion: String,
    val color: String = "yellow",
    val comment: String? = null,
    val createdAt: Long,
    val updatedAt: Long,
    val revision: Long = 0,
) {
    val isLocalOnly get() = isLocalId(id)

    val input: HighlightInput
        get() = HighlightInput(
            quote = QuoteSelector(quoteExact, quotePrefix, quoteSuffix),
            position = PositionSelector(positionStart, positionEnd),
            contentVersion = contentVersion,
            color = color,
            comment = comment,
        )

    fun applying(dto: HighlightDto) = copy(
        articleId = dto.articleId,
        quoteExact = dto.quote.exact,
        quotePrefix = dto.quote.prefix,
        quoteSuffix = dto.quote.suffix,
        positionStart = dto.position.start,
        positionEnd = dto.position.end,
        contentVersion = dto.contentVersion.orEmpty(),
        color = dto.color,
        comment = dto.comment,
        createdAt = dto.createdAt?.toEpochMilli() ?: createdAt,
        updatedAt = dto.updatedAt?.toEpochMilli() ?: updatedAt,
        revision = dto.revision,
    )

    fun applying(input: HighlightInput) = copy(
        quoteExact = input.quote.exact,
        quotePrefix = input.quote.prefix,
        quoteSuffix = input.quote.suffix,
        positionStart = input.position.start,
        positionEnd = input.position.end,
        contentVersion = input.contentVersion,
        color = input.color,
        comment = input.comment,
        updatedAt = System.currentTimeMillis(),
    )

    companion object {
        fun from(dto: HighlightDto): Highlight {
            val now = System.currentTimeMillis()
            return Highlight(
                id = dto.id, articleId = dto.articleId,
                quoteExact = "", quotePrefix = "", quoteSuffix = "",
                positionStart = 0, positionEnd = 0, contentVersion = "",
                createdAt = now, updatedAt = now,
            ).applying(dto)
        }

        fun local(localId: String, articleId: String, input: HighlightInput): Highlight {
            val now = System.currentTimeMillis()
            return Highlight(
                id = localId, articleId = articleId,
                quoteExact = "", quotePrefix = "", quoteSuffix = "",
                positionStart = 0, positionEnd = 0, contentVersion = "",
                createdAt = now, updatedAt = now,
            ).applying(input)
        }
    }
}

@Entity(tableName = "folders")
data class Folder(
    @PrimaryKey val id: String,
    val name: String,
    val position: Int = 0,
    val articleCount: Int = 0,
)

/** Tags are matched case-insensitively by the server; [key] is the lowercased name. */
@Entity(tableName = "tags")
data class Tag(
    @PrimaryKey val key: String,
    val name: String,
    val articleCount: Int = 0,
) {
    companion object {
        fun named(name: String, articleCount: Int = 0) = Tag(name.lowercase(), name, articleCount)
    }
}

enum class ChangeKind { SaveArticle, PatchArticle, DeleteArticle, CreateHighlight, UpdateHighlight, DeleteHighlight }

/** A local change waiting to be sent to the server, replayed in [seq] order. */
@Entity(tableName = "pending_changes", indices = [Index("targetId"), Index("articleId")])
data class PendingChange(
    @PrimaryKey(autoGenerate = true) val seq: Long = 0,
    val kind: ChangeKind,
    /** Article id for article changes, highlight id for highlight changes. */
    val targetId: String,
    /** The article a highlight belongs to; needed to create it. */
    val articleId: String? = null,
    val payload: String? = null,
    val attempts: Int = 0,
    val lastError: String? = null,
    val createdAt: Long = System.currentTimeMillis(),
)

@Entity(tableName = "sync_state")
data class SyncState(
    @PrimaryKey val id: Int = 1,
    val cursor: Long? = null,
    val lastSyncedAt: Long? = null,
    val lastError: String? = null,
)
