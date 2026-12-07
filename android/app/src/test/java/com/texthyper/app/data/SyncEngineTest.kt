package com.texthyper.app.data

import com.texthyper.app.FakeServer
import com.texthyper.app.api.ApiError
import com.texthyper.app.api.ArticlePatch
import com.texthyper.app.api.HighlightInput
import com.texthyper.app.api.PositionSelector
import com.texthyper.app.api.QuoteSelector
import com.texthyper.app.api.SaveArticleInput
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SyncEngineTest : DatabaseTest() {
    private val server = FakeServer(pageSize = 2)
    private val engine by lazy { SyncEngine(db, storage) { server } }
    private val local get() = LocalChanges(db, storage)

    @Test
    fun firstSyncPullsTheAccountPageByPageAndDownloadsContent() = runTest {
        repeat(3) { server.addArticle("Story $it", html = """<p>Story $it</p><img src="https://cdn.example/$it.jpg">""") }
        val outcome = engine.sync()

        assertNull(outcome.error)
        assertEquals(3, outcome.pulled)
        assertEquals(3, outcome.downloaded)
        assertEquals(listOf("sync:0", "sync:2"), server.calls.filter { it.startsWith("sync") })
        val first = dao.article("100")!!
        assertTrue(first.hasContent)
        assertTrue(first.imagesDownloaded)
        assertEquals("<p>Story 0</p><img src=\"https://cdn.example/0.jpg\">", storage.content("100"))
        assertEquals(setOf("https://cdn.example/0.jpg"), storage.imageManifest("100").keys)
    }

    @Test
    fun theFirstSyncReportsTheLibraryComingInAndLaterOnesStayQuiet() = runTest {
        repeat(3) { server.addArticle("Story $it") }
        val seen = mutableListOf<SyncProgress>()
        val watching = backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) { engine.progress.toList(seen) }

        engine.sync()
        val first = seen.filterIsInstance<SyncProgress.Pulling>()
        assertEquals(listOf(0, 2, 3), first.map { it.articles })
        assertTrue(first.all { it.first && it.isLong })
        assertEquals(SyncProgress.Idle, seen.last())

        seen.clear()
        server.addArticle("One more")
        engine.sync()
        val second = seen.filterIsInstance<SyncProgress.Pulling>()
        assertEquals(listOf(1), second.map { it.articles })
        assertFalse(second.single().isLong)

        seen.clear()
        repeat(3) { server.addArticle("Batch $it") }
        engine.sync()
        assertTrue(seen.filterIsInstance<SyncProgress.Pulling>().first().isLong)
        watching.cancel()
    }

    @Test
    fun theLibraryCountsAsSyncedOnceItIsInEvenIfBodiesFail() = runTest {
        server.addArticle("One")
        server.failArticles = true
        val outcome = engine.sync()
        assertNotNull(outcome.error)
        assertNotNull(dao.syncState()!!.lastSyncedAt)
        assertNotNull(dao.syncState()!!.lastError)
    }

    @Test
    fun secondSyncIsIncremental() = runTest {
        server.addArticle("One")
        engine.sync()
        server.calls.clear()
        server.addArticle("Two")
        engine.sync()
        assertEquals(listOf("sync:1", "article:101"), server.calls)
    }

    @Test
    fun queuedChangesUploadInOrderAndTakeServerIds() = runTest {
        server.addArticle("Existing")
        engine.sync()
        server.calls.clear()

        val saved = local.save(SaveArticleInput(url = "https://example.com/offline"))
        local.patch(saved.id, ArticlePatch(liked = true))
        local.patch("100", ArticlePatch(archived = true))
        val highlight = local.createHighlight("100", HighlightInput(QuoteSelector("Existing"), PositionSelector(0, 8), "v-100-1", comment = "note"))

        val outcome = engine.sync()

        assertNull(outcome.error)
        assertEquals(4, outcome.pushed)
        assertTrue(dao.pendingChanges().isEmpty())
        assertEquals(listOf("save:https://example.com/offline", "patch:101", "patch:100", "highlight:100"), server.calls.take(4))
        assertNull(dao.article(saved.id))
        assertEquals(true, server.articles["101"]?.liked)
        assertEquals(true, server.articles["100"]?.archived)
        assertNull(dao.highlight(highlight.id))
        assertEquals("note", server.highlights.values.single().comment)
        assertEquals(1, dao.highlights("100").size)
    }

    @Test
    fun offlineKeepsTheQueueAndReportsTheError() = runTest {
        server.addArticle("Existing")
        engine.sync()
        server.offline = true
        local.patch("100", ArticlePatch(liked = true))

        val outcome = engine.sync()

        assertEquals(ApiError.Offline, outcome.error)
        assertEquals(1, dao.pendingChanges().single().attempts)
        assertTrue(dao.article("100")!!.liked)

        server.offline = false
        assertNull(engine.sync().error)
        assertTrue(dao.pendingChanges().isEmpty())
        assertEquals(true, server.articles["100"]?.liked)
    }

    @Test
    fun anOverlappingSyncWaitsForTheRunningOneAndSharesItsOutcome() = runTest {
        server.addArticle("One")
        val gate = CompletableDeferred<Unit>()
        server.syncGate = gate
        val first = async { engine.sync() }
        server.syncEntered.await()

        val second = async(start = CoroutineStart.UNDISPATCHED) { engine.sync() }
        assertFalse(second.isCompleted)

        gate.complete(Unit)
        assertEquals(1, first.await().pulled)
        assertEquals(first.await(), second.await())
        assertEquals(listOf("sync:0"), server.calls.filter { it.startsWith("sync") })
    }

    @Test
    fun aChangeTheServerRejectsForGoodIsDropped() = runTest {
        server.addArticle("Existing")
        engine.sync()
        server.articles.remove("100")
        local.patch("100", ArticlePatch(liked = true))
        engine.sync()
        assertTrue(dao.pendingChanges().isEmpty())
    }

    @Test
    fun serverDeletionRemovesLocalCopy() = runTest {
        server.addArticle("Doomed")
        engine.sync()
        assertNotNull(storage.content("100"))
        server.deleteArticleOnServer("100")
        engine.sync()
        assertNull(dao.article("100"))
        assertNull(storage.content("100"))
    }

    @Test
    fun localDeletionReachesServer() = runTest {
        server.addArticle("Mine")
        engine.sync()
        local.delete("100")
        engine.sync()
        assertTrue("100" !in server.articles)
        assertNull(dao.article("100"))
    }
}
