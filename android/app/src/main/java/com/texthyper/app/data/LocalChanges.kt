package com.texthyper.app.data

import androidx.room.withTransaction
import com.texthyper.app.api.ApiJson
import com.texthyper.app.api.ArticlePatch
import com.texthyper.app.api.HighlightInput
import com.texthyper.app.api.SaveArticleInput
import java.util.UUID

/**
 * Every edit the user makes goes through here: it is applied to the local
 * store at once and queued for the server. The queue is replayed by
 * [SyncEngine.push].
 */
class LocalChanges(private val db: TexthyperDatabase, private val storage: ArticleStorage?) {
    private val dao = db.library()

    suspend fun save(input: SaveArticleInput): Article = db.withTransaction {
        dao.articleByUrl(input.url)?.let { return@withTransaction it }
        val localId = newLocalId()
        val article = Article.localSave(input, localId)
        dao.upsert(article)
        input.tags.orEmpty().forEach { dao.insertIfMissing(Tag.named(it, 1)) }
        dao.insert(PendingChange(kind = ChangeKind.SaveArticle, targetId = localId, payload = ApiJson.encodeToString(input)))
        article
    }

    suspend fun patch(articleId: String, patch: ArticlePatch) {
        if (patch.isEmpty) return
        db.withTransaction {
            val article = dao.article(articleId) ?: return@withTransaction
            dao.upsert(article.applying(patch).copy(updatedAt = System.currentTimeMillis()))
            patch.tags?.forEach { dao.insertIfMissing(Tag.named(it, 1)) }
            // One queued patch per article; later edits fold into it.
            val existing = dao.pendingChanges(articleId).firstOrNull { it.kind == ChangeKind.PatchArticle }
            if (existing != null) {
                val merged = (existing.decode<ArticlePatch>() ?: ArticlePatch()).merging(patch)
                dao.update(existing.copy(payload = ApiJson.encodeToString(merged)))
            } else {
                dao.insert(PendingChange(kind = ChangeKind.PatchArticle, targetId = articleId, payload = ApiJson.encodeToString(patch)))
            }
        }
    }

    suspend fun delete(articleId: String) = db.withTransaction {
        dao.pendingChanges(articleId).forEach { dao.deletePendingChange(it.seq) }
        for (highlight in dao.highlights(articleId)) {
            dao.pendingChanges(highlight.id).forEach { dao.deletePendingChange(it.seq) }
            dao.deleteHighlight(highlight.id)
        }
        dao.deleteArticle(articleId)
        storage?.delete(articleId)
        if (!isLocalId(articleId)) {
            dao.insert(PendingChange(kind = ChangeKind.DeleteArticle, targetId = articleId))
        }
    }

    suspend fun createHighlight(articleId: String, input: HighlightInput): Highlight = db.withTransaction {
        val highlight = Highlight.local(newLocalId(), articleId, input)
        dao.upsert(highlight)
        dao.recountHighlights(articleId)
        dao.insert(
            PendingChange(
                kind = ChangeKind.CreateHighlight,
                targetId = highlight.id,
                articleId = articleId,
                payload = ApiJson.encodeToString(input),
            ),
        )
        highlight
    }

    suspend fun updateHighlight(highlightId: String, color: String? = null, comment: String? = null, clearComment: Boolean = false) {
        db.withTransaction {
            val highlight = dao.highlight(highlightId) ?: return@withTransaction
            val input = highlight.input.copy(
                color = color ?: highlight.color,
                comment = if (clearComment) null else comment ?: highlight.comment,
            )
            dao.upsert(highlight.applying(input))
            val payload = ApiJson.encodeToString(input)
            val pending = dao.pendingChanges(highlightId)
            // Not uploaded yet: the create carries the latest state.
            val create = pending.firstOrNull { it.kind == ChangeKind.CreateHighlight }
            val update = pending.firstOrNull { it.kind == ChangeKind.UpdateHighlight }
            when {
                create != null -> dao.update(create.copy(payload = payload))
                update != null -> dao.update(update.copy(payload = payload))
                else -> dao.insert(
                    PendingChange(kind = ChangeKind.UpdateHighlight, targetId = highlightId, articleId = highlight.articleId, payload = payload),
                )
            }
        }
    }

    suspend fun deleteHighlight(highlightId: String) = db.withTransaction {
        val highlight = dao.highlight(highlightId) ?: return@withTransaction
        val pending = dao.pendingChanges(highlightId)
        val neverUploaded = highlight.isLocalOnly || pending.any { it.kind == ChangeKind.CreateHighlight }
        pending.forEach { dao.deletePendingChange(it.seq) }
        dao.deleteHighlight(highlightId)
        dao.recountHighlights(highlight.articleId)
        if (!neverUploaded) {
            dao.insert(PendingChange(kind = ChangeKind.DeleteHighlight, targetId = highlightId))
        }
    }

    private fun newLocalId() = "$LOCAL_ID_PREFIX${UUID.randomUUID()}"
}
