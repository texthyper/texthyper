package com.texthyper.app.data

import androidx.room.withTransaction
import com.texthyper.app.api.ArticleDto
import com.texthyper.app.api.ArticlePatch
import com.texthyper.app.api.FolderChange
import com.texthyper.app.api.FolderDto
import com.texthyper.app.api.HighlightDto
import com.texthyper.app.api.HighlightInput
import com.texthyper.app.api.PositionSelector
import com.texthyper.app.api.QuoteSelector
import com.texthyper.app.api.SaveArticleInput
import com.texthyper.app.api.SyncResponse
import com.texthyper.app.api.Tombstone
import java.io.File
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MergeTest : DatabaseTest() {
    private val merge get() = Merge(dao, storage)
    private val local get() = LocalChanges(db, storage)

    private fun article(id: String, title: String = "Article $id", revision: Long = 1, version: String? = "v1", folderId: String? = null) =
        ArticleDto(id = id, url = "https://example.com/$id", title = title, revision = revision, contentVersion = version, folderId = folderId)

    private fun highlight(id: String, articleId: String, comment: String? = null, revision: Long = 1) =
        HighlightDto(id, articleId, QuoteSelector("text $id"), PositionSelector(0, 4), "v1", comment = comment, revision = revision)

    private val input = HighlightInput(QuoteSelector("quoted"), PositionSelector(10, 16), "v1")

    private suspend fun apply(response: SyncResponse) = db.withTransaction { merge.apply(response) }

    @Test
    fun insertsAndUpdatesArticlesFromServer() = runTest {
        apply(SyncResponse(cursor = 1, articles = listOf(article("1"))))
        assertEquals("Article 1", dao.article("1")?.title)
        apply(SyncResponse(cursor = 2, articles = listOf(article("1", title = "Renamed", revision = 2))))
        assertEquals("Renamed", dao.article("1")?.title)
    }

    @Test
    fun anOlderServerCopyDoesNotOverwriteANewerLocalOne() = runTest {
        apply(SyncResponse(cursor = 5, articles = listOf(article("1", title = "New", revision = 5))))
        apply(SyncResponse(cursor = 5, articles = listOf(article("1", title = "Old", revision = 3))))
        assertEquals("New", dao.article("1")?.title)
    }

    @Test
    fun starterArticlesDoNotCountAsSaved() = runTest {
        apply(SyncResponse(cursor = 1, articles = listOf(article("1").copy(starter = true))))
        assertTrue(dao.observeNothingSaved().first())
        apply(SyncResponse(cursor = 2, articles = listOf(article("2", revision = 2))))
        assertFalse(dao.observeNothingSaved().first())
    }

    @Test
    fun serverContentVersionChangeMarksOfflineCopyStale() = runTest {
        apply(SyncResponse(cursor = 1, articles = listOf(article("1"))))
        dao.upsert(dao.article("1")!!.copy(downloadedContentVersion = "v1"))
        assertFalse(dao.article("1")!!.needsContentDownload)
        apply(SyncResponse(cursor = 2, articles = listOf(article("1", version = "v2", revision = 2))))
        assertTrue(dao.article("1")!!.needsContentDownload)
    }

    @Test
    fun insertsHighlightsAndCountsThem() = runTest {
        apply(SyncResponse(cursor = 3, articles = listOf(article("1")), highlights = listOf(highlight("10", "1"), highlight("11", "1"))))
        assertEquals(2, dao.highlights("1").size)
        assertEquals(2, dao.article("1")?.highlightCount)
    }

    @Test
    fun tombstoneRemovesArticleHighlightsQueuedChangesAndFiles() = runTest {
        apply(SyncResponse(cursor = 2, articles = listOf(article("1")), highlights = listOf(highlight("10", "1"))))
        local.patch("1", ArticlePatch(liked = true))
        local.updateHighlight("10", comment = "note")
        val file = File(storage.directory("1"), "content.html").touch()

        apply(SyncResponse(cursor = 3, deletions = listOf(Tombstone("article", "1", 3))))

        assertNull(dao.article("1"))
        assertTrue(dao.highlights("1").isEmpty())
        assertTrue(dao.pendingChanges().isEmpty())
        assertFalse(file.exists())
    }

    @Test
    fun highlightTombstoneRecountsTheArticle() = runTest {
        apply(SyncResponse(cursor = 3, articles = listOf(article("1")), highlights = listOf(highlight("10", "1"), highlight("11", "1"))))
        apply(SyncResponse(cursor = 4, deletions = listOf(Tombstone("highlight", "10", 4))))
        assertEquals(1, dao.article("1")?.highlightCount)
    }

    @Test
    fun folderTombstoneMovesArticlesHome() = runTest {
        apply(SyncResponse(cursor = 2, folders = listOf(FolderDto("5", "Work")), articles = listOf(article("1", folderId = "5"))))
        apply(SyncResponse(cursor = 3, deletions = listOf(Tombstone("folder", "5", 3))))
        assertNull(dao.folder("5"))
        assertNull(dao.article("1")?.folderId)
    }

    @Test
    fun queuedPatchWinsOverServerUntilUploaded() = runTest {
        apply(SyncResponse(cursor = 1, articles = listOf(article("1"))))
        local.patch("1", ArticlePatch(archived = true))
        apply(SyncResponse(cursor = 2, articles = listOf(article("1", title = "Server title", revision = 2))))
        val merged = dao.article("1")!!
        assertTrue(merged.archived)
        assertEquals("Server title", merged.title)
    }

    @Test
    fun queuedPatchesCoalesceIntoOne() = runTest {
        apply(SyncResponse(cursor = 1, articles = listOf(article("1"))))
        local.patch("1", ArticlePatch(liked = true))
        local.patch("1", ArticlePatch(folder = FolderChange.MoveTo("5")))
        local.patch("1", ArticlePatch(liked = false))
        val change = dao.pendingChanges().single()
        val patch = change.decode<ArticlePatch>()!!
        assertEquals(false, patch.liked)
        assertEquals(FolderChange.MoveTo("5"), patch.folder)
    }

    @Test
    fun locallyDeletedArticleIsNotResurrectedByServer() = runTest {
        apply(SyncResponse(cursor = 1, articles = listOf(article("1"))))
        local.delete("1")
        apply(SyncResponse(cursor = 2, articles = listOf(article("1", revision = 2))))
        assertNull(dao.article("1"))
        assertEquals(ChangeKind.DeleteArticle, dao.pendingChanges().single().kind)
    }

    @Test
    fun deletingNeverUploadedArticleQueuesNothing() = runTest {
        val saved = local.save(SaveArticleInput(url = "https://example.com/new"))
        local.delete(saved.id)
        assertTrue(dao.pendingChanges().isEmpty())
    }

    @Test
    fun queuedHighlightEditWinsOverServer() = runTest {
        apply(SyncResponse(cursor = 2, articles = listOf(article("1")), highlights = listOf(highlight("10", "1"))))
        local.updateHighlight("10", comment = "mine")
        apply(SyncResponse(cursor = 3, highlights = listOf(highlight("10", "1", comment = "theirs", revision = 3))))
        assertEquals("mine", dao.highlight("10")?.comment)
    }

    @Test
    fun editingUnsyncedHighlightUpdatesItsCreate() = runTest {
        apply(SyncResponse(cursor = 1, articles = listOf(article("1"))))
        val created = local.createHighlight("1", input)
        local.updateHighlight(created.id, comment = "later note", color = "blue")
        val change = dao.pendingChanges().single()
        assertEquals(ChangeKind.CreateHighlight, change.kind)
        val queued = change.decode<HighlightInput>()!!
        assertEquals("later note", queued.comment)
        assertEquals("blue", queued.color)
    }

    @Test
    fun deletingUnsyncedHighlightQueuesNothing() = runTest {
        apply(SyncResponse(cursor = 1, articles = listOf(article("1"))))
        val created = local.createHighlight("1", input)
        local.deleteHighlight(created.id)
        assertTrue(dao.pendingChanges().isEmpty())
        assertEquals(0, dao.article("1")?.highlightCount)
    }

    @Test
    fun uploadedSaveReplacesPlaceholderAndRemapsDependents() = runTest {
        val placeholder = local.save(SaveArticleInput(url = "https://example.com/offline"))
        local.patch(placeholder.id, ArticlePatch(liked = true))
        val highlight = local.createHighlight(placeholder.id, input)

        db.withTransaction { merge.replaceLocalArticle(placeholder.id, article("77").copy(url = "https://example.com/offline")) }

        assertNull(dao.article(placeholder.id))
        assertEquals("77", dao.highlight(highlight.id)?.articleId)
        val pending = dao.pendingChanges()
        assertEquals("77", pending.first { it.kind == ChangeKind.PatchArticle }.targetId)
        assertEquals("77", pending.first { it.kind == ChangeKind.CreateHighlight }.articleId)
    }

    @Test
    fun uploadedSaveOfAKnownUrlDropsThePlaceholder() = runTest {
        apply(SyncResponse(cursor = 1, articles = listOf(article("1"))))
        dao.upsert(Article.localSave(SaveArticleInput(url = "https://example.com/dupe"), "local-x"))
        db.withTransaction { merge.replaceLocalArticle("local-x", article("1")) }
        assertNull(dao.article("local-x"))
        assertEquals("Article 1", dao.article("1")?.title)
    }

    @Test
    fun uploadedHighlightTakesServerId() = runTest {
        apply(SyncResponse(cursor = 1, articles = listOf(article("1"))))
        val created = local.createHighlight("1", input)
        db.withTransaction { merge.replaceLocalHighlight(created.id, highlight("55", "1")) }
        assertNull(dao.highlight(created.id))
        assertEquals("1", dao.highlight("55")?.articleId)
        assertEquals(1, dao.article("1")?.highlightCount)
    }
}
