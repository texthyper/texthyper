package com.texthyper.app

import com.texthyper.app.api.ApiClient
import com.texthyper.app.api.PromptEvent
import com.texthyper.app.api.ApiError
import com.texthyper.app.api.ArticleDto
import com.texthyper.app.api.ArticlePatch
import com.texthyper.app.api.ArticleReportInput
import com.texthyper.app.api.FolderChange
import com.texthyper.app.api.FolderDto
import com.texthyper.app.api.FoundingOffer
import com.texthyper.app.api.HighlightDto
import com.texthyper.app.api.HighlightInput
import com.texthyper.app.api.SaveArticleInput
import com.texthyper.app.api.SyncResponse
import com.texthyper.app.api.Tombstone
import java.time.Instant
import kotlinx.coroutines.CompletableDeferred

/** The documented /api/v1 behaviour in memory: one revision sequence, tombstones, paged sync. */
class FakeServer(private val pageSize: Int = 200) : ApiClient {
    private var revision = 0L
    private var nextId = 100
    val articles = linkedMapOf<String, ArticleDto>()
    val highlights = linkedMapOf<String, HighlightDto>()
    val folders = linkedMapOf<String, FolderDto>()
    val tombstones = mutableListOf<Tombstone>()
    var offline = false

    /** The server answers `sync`, then drops out before article bodies are fetched. */
    var failArticles = false
    val calls = mutableListOf<String>()

    /** When set, `sync` signals [syncEntered] and waits for it, to hold a sync mid-flight. */
    var syncGate: CompletableDeferred<Unit>? = null
    val syncEntered = CompletableDeferred<Unit>()

    private fun bump() = ++revision

    fun addArticle(title: String, url: String = "https://example.com/${title.lowercase().replace(' ', '-')}", html: String = "<p>$title body.</p>"): ArticleDto {
        val id = (nextId++).toString()
        val dto = ArticleDto(
            id = id, url = url, title = title, status = "ready", revision = bump(),
            contentHtml = html, contentVersion = "v-$id-1",
            savedAt = Instant.parse("2026-10-20T10:00:00Z").plusSeconds(id.toLong()),
        )
        articles[id] = dto
        return dto
    }

    fun deleteArticleOnServer(id: String) {
        articles.remove(id)
        highlights.values.filter { it.articleId == id }.forEach { deleteHighlightOnServer(it.id) }
        tombstones += Tombstone("article", id, bump())
    }

    fun deleteHighlightOnServer(id: String) {
        highlights.remove(id)
        tombstones += Tombstone("highlight", id, bump())
    }

    fun touch(id: String, change: (ArticleDto) -> ArticleDto) {
        articles[id] = change(articles.getValue(id)).copy(revision = bump())
    }

    private fun check() {
        if (offline) throw ApiError.Offline
    }

    override suspend fun foundingOffer() = FoundingOffer(open = true, limit = 1000).also { check() }
    override suspend fun requestLoginCode(email: String) = check()
    override suspend fun signIn(email: String, code: String, deviceName: String) = "th_test".also { check() }
    override suspend fun signOut() = check()
    override suspend fun requestDeletionCode() = check()
    override suspend fun deleteAccount(code: String) = check()

    override suspend fun sync(since: Long?): SyncResponse {
        syncGate?.let {
            syncEntered.complete(Unit)
            it.await()
        }
        check()
        calls += "sync:${since ?: 0}"
        val after = since ?: 0
        data class Change(val revision: Long, val item: Any)
        val changes = (
            articles.values.map { Change(it.revision, it.copy(contentHtml = null, contentVersion = it.contentVersion)) } +
                highlights.values.map { Change(it.revision, it) } +
                folders.values.map { Change(it.revision, it) } +
                tombstones.map { Change(it.revision, it) }
            ).filter { it.revision > after }.sortedBy { it.revision }
        val page = changes.take(pageSize)
        return SyncResponse(
            cursor = page.lastOrNull()?.revision ?: after,
            hasMore = changes.size > pageSize,
            articles = page.mapNotNull { it.item as? ArticleDto },
            highlights = page.mapNotNull { it.item as? HighlightDto },
            folders = page.mapNotNull { it.item as? FolderDto },
            deletions = page.mapNotNull { it.item as? Tombstone },
        )
    }

    override suspend fun search(query: String): List<ArticleDto> {
        check()
        calls += "search:$query"
        return articles.values
            .filter { it.title.orEmpty().contains(query, ignoreCase = true) || it.contentHtml.orEmpty().contains(query, ignoreCase = true) }
            .map { it.copy(contentHtml = null) }
    }

    override suspend fun article(id: String): ArticleDto {
        check()
        if (failArticles) throw ApiError.Unreachable("example.com")
        calls += "article:$id"
        val dto = articles[id] ?: throw ApiError.NotFound
        return dto.copy(highlights = highlights.values.filter { it.articleId == id })
    }

    override suspend fun saveArticle(input: SaveArticleInput): ArticleDto {
        check()
        calls += "save:${input.url}"
        articles.values.firstOrNull { it.url == input.url }?.let { return it }
        val id = (nextId++).toString()
        val dto = ArticleDto(
            id = id, url = input.url, title = "", status = "pending", revision = bump(),
            folderId = input.folderId, tags = input.tags.orEmpty(), archived = input.archived ?: false,
            savedAt = Instant.now(),
        )
        articles[id] = dto
        return dto
    }

    override suspend fun updateArticle(id: String, patch: ArticlePatch): ArticleDto {
        check()
        calls += "patch:$id"
        val dto = articles[id] ?: throw ApiError.NotFound
        val updated = dto.copy(
            title = patch.title ?: dto.title,
            liked = patch.liked ?: dto.liked,
            archived = patch.archived ?: dto.archived,
            folderId = when (val f = patch.folder) {
                is FolderChange.MoveTo -> f.id
                FolderChange.Clear -> null
                null -> dto.folderId
            },
            tags = patch.tags ?: dto.tags,
            progress = patch.progress ?: dto.progress,
            revision = bump(),
        )
        articles[id] = updated
        return updated
    }

    override suspend fun deleteArticle(id: String) {
        check()
        calls += "delete:$id"
        if (!articles.containsKey(id)) throw ApiError.NotFound
        deleteArticleOnServer(id)
    }

    override suspend fun reportArticle(id: String, input: ArticleReportInput) {
        check()
        calls += "report:$id"
    }

    override suspend fun recordPromptEvent(event: PromptEvent) {
        check()
        calls += "prompt:${event.prompt}:${event.name}"
    }

    override suspend fun createHighlight(articleId: String, input: HighlightInput): HighlightDto {
        check()
        calls += "highlight:$articleId"
        if (!articles.containsKey(articleId)) throw ApiError.NotFound
        val id = (nextId++).toString()
        val dto = HighlightDto(
            id = id, articleId = articleId, quote = input.quote, position = input.position,
            contentVersion = input.contentVersion, color = input.color, comment = input.comment, revision = bump(),
        )
        highlights[id] = dto
        touch(articleId) { it.copy(highlightsCount = highlights.values.count { h -> h.articleId == articleId }) }
        return dto
    }

    override suspend fun updateHighlight(id: String, input: HighlightInput): HighlightDto {
        check()
        calls += "updateHighlight:$id"
        val dto = highlights[id] ?: throw ApiError.NotFound
        val updated = dto.copy(color = input.color, comment = input.comment, revision = bump())
        highlights[id] = updated
        return updated
    }

    override suspend fun deleteHighlight(id: String) {
        check()
        calls += "deleteHighlight:$id"
        if (!highlights.containsKey(id)) throw ApiError.NotFound
        deleteHighlightOnServer(id)
    }

    override suspend fun createFolder(name: String): FolderDto {
        check()
        val dto = FolderDto((nextId++).toString(), name, revision = bump())
        folders[dto.id] = dto
        return dto
    }

    override suspend fun download(url: String): ByteArray {
        check()
        return byteArrayOf(1, 2, 3)
    }
}
