package com.texthyper.app.data

import com.texthyper.app.api.ApiJson
import com.texthyper.app.api.ArticleDto
import com.texthyper.app.api.ArticlePatch
import com.texthyper.app.api.FolderDto
import com.texthyper.app.api.HighlightDto
import com.texthyper.app.api.HighlightInput
import com.texthyper.app.api.SyncResponse
import com.texthyper.app.api.TagDto
import com.texthyper.app.api.Tombstone

/**
 * Applies what the server sends to the local store without losing edits that
 * are still queued for upload. The server owns every field; a queued local
 * change wins for the fields it touched until it has been uploaded, after
 * which the next sync brings the server's view. Callers run these inside a
 * transaction.
 */
class Merge(private val dao: LibraryDao, private val storage: ArticleStorage?) {

    suspend fun apply(response: SyncResponse) {
        response.folders.forEach { upsert(it) }
        response.tags.forEach { upsert(it) }
        response.articles.forEach { upsert(it) }
        response.highlights.forEach { upsert(it) }
        response.deletions.forEach { apply(it) }
    }

    suspend fun upsert(dto: ArticleDto) {
        val pending = dao.pendingChanges(dto.id)
        // Deleted here, not yet on the server: do not bring it back.
        if (pending.any { it.kind == ChangeKind.DeleteArticle }) return
        val existing = dao.article(dto.id)
        // A higher local revision is a newer state (our own write's response).
        if (existing != null && existing.revision > dto.revision && dto.revision > 0) return
        var article = existing?.applying(dto) ?: Article.from(dto)
        pending.filter { it.kind == ChangeKind.PatchArticle }.forEach { change ->
            change.decode<ArticlePatch>()?.let { article = article.applying(it) }
        }
        dao.upsert(article)
        dto.highlights?.forEach { upsert(it) }
    }

    suspend fun upsert(dto: HighlightDto) {
        val pending = dao.pendingChanges(dto.id)
        if (pending.any { it.kind == ChangeKind.DeleteHighlight }) return
        val existing = dao.highlight(dto.id)
        if (existing != null && existing.revision > dto.revision && dto.revision > 0) return
        var highlight = existing?.applying(dto) ?: Highlight.from(dto)
        pending.filter { it.kind == ChangeKind.UpdateHighlight }.forEach { change ->
            change.decode<HighlightInput>()?.let { highlight = highlight.applying(it) }
        }
        dao.upsert(highlight)
        if (existing == null) dao.recountHighlights(dto.articleId)
    }

    suspend fun upsert(dto: FolderDto) {
        val existing = dao.folder(dto.id)
        dao.upsert(
            Folder(
                id = dto.id,
                name = dto.name,
                position = dto.position ?: existing?.position ?: 0,
                articleCount = dto.articleCount ?: existing?.articleCount ?: 0,
            ),
        )
    }

    suspend fun upsert(dto: TagDto) {
        val existing = dao.tag(dto.name.lowercase())
        dao.upsert(Tag.named(dto.name, dto.articleCount ?: existing?.articleCount ?: 0))
    }

    suspend fun apply(tombstone: Tombstone) {
        when (tombstone.type) {
            "article" -> {
                dao.article(tombstone.id) ?: return
                for (highlight in dao.highlights(tombstone.id)) {
                    dao.pendingChanges(highlight.id).forEach { dao.deletePendingChange(it.seq) }
                    dao.deleteHighlight(highlight.id)
                }
                dao.pendingChanges(tombstone.id).forEach { dao.deletePendingChange(it.seq) }
                storage?.delete(tombstone.id)
                dao.deleteArticle(tombstone.id)
            }
            "highlight" -> {
                val highlight = dao.highlight(tombstone.id) ?: return
                dao.pendingChanges(highlight.id).forEach { dao.deletePendingChange(it.seq) }
                dao.deleteHighlight(highlight.id)
                dao.recountHighlights(highlight.articleId)
            }
            "folder" -> {
                dao.clearFolder(tombstone.id)
                dao.deleteFolder(tombstone.id)
            }
            // Tag tombstones carry the tag's id; we key tags by name, and the
            // server also rewrites every article that had it, so a full
            // refresh of counts comes with the next sync.
            "tag" -> Unit
        }
    }

    /** A local placeholder (saved offline) became a real server record. */
    suspend fun replaceLocalArticle(localId: String, dto: ArticleDto) {
        val placeholder = dao.article(localId)
        val existing = dao.article(dto.id)
        when {
            // The server already knew this URL; drop the placeholder.
            existing != null && existing.id != localId -> {
                if (placeholder != null) dao.deleteArticle(localId)
                dao.upsert(existing.applying(dto))
            }
            placeholder != null -> {
                dao.deleteArticle(localId)
                dao.upsert(placeholder.copy(id = dto.id).applying(dto))
            }
            else -> dao.upsert(Article.from(dto))
        }
        dao.moveHighlights(localId, dto.id)
        dao.reparentPendingChanges(localId, dto.id)
        dao.retargetPendingChanges(localId, dto.id)
        storage?.let { storage ->
            val dir = storage.directory(localId)
            if (dir.exists()) dir.renameTo(storage.directory(dto.id))
        }
    }

    suspend fun replaceLocalHighlight(localId: String, dto: HighlightDto) {
        val local = dao.highlight(localId)
        dao.deleteHighlight(localId)
        dao.upsert(local?.copy(id = dto.id)?.applying(dto) ?: Highlight.from(dto))
        dao.retargetPendingChanges(localId, dto.id)
    }
}

inline fun <reified T> PendingChange.decode(): T? =
    payload?.let { runCatching { ApiJson.decodeFromString<T>(it) }.getOrNull() }
