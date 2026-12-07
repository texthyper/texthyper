package com.texthyper.app.data

import androidx.room.withTransaction
import com.texthyper.app.api.ApiClient
import com.texthyper.app.api.ApiError
import com.texthyper.app.api.ArticlePatch
import com.texthyper.app.api.HighlightInput
import com.texthyper.app.api.SaveArticleInput
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.sync.withPermit

data class SyncOutcome(val pushed: Int = 0, val pulled: Int = 0, val downloaded: Int = 0, val error: ApiError? = null)

sealed interface SyncProgress {
    data object Idle : SyncProgress
    data object Pushing : SyncProgress
    /**
     * [first] is the account's first sync: the library is still coming in.
     * [isLong] is worth showing in the library; the quick syncs after every
     * edit, one page at most, stay quiet.
     */
    data class Pulling(val articles: Int, val first: Boolean = false, val more: Boolean = false) : SyncProgress {
        val isLong get() = first || more
    }
    data object DownloadingContent : SyncProgress
}

/**
 * Does all the talking to the server: uploads queued changes, pulls what
 * changed, and downloads article bodies and images for offline reading.
 */
class SyncEngine(
    private val db: TexthyperDatabase,
    private val storage: ArticleStorage,
    private val client: () -> ApiClient,
) {
    private val dao = db.library()
    private val merge = Merge(dao, storage)
    private val running = Mutex()
    private val _progress = MutableStateFlow<SyncProgress>(SyncProgress.Idle)
    val progress: StateFlow<SyncProgress> = _progress.asStateFlow()

    @Volatile private var lastOutcome = SyncOutcome()

    /** Upload, download, fetch bodies. An overlapping call waits for the running sync and returns its outcome. */
    suspend fun sync(contentLimit: Int = 20): SyncOutcome {
        if (!running.tryLock()) {
            running.withLock { }
            return lastOutcome
        }
        var outcome = SyncOutcome()
        try {
            val first = dao.syncState()?.lastSyncedAt == null
            _progress.value = if (first) SyncProgress.Pulling(0, first = true) else SyncProgress.Pushing
            val pushed = push()
            val pulled = pull(first)
            // The library is current; bodies follow quietly.
            dao.upsert((dao.syncState() ?: SyncState()).copy(lastSyncedAt = System.currentTimeMillis(), lastError = null))
            _progress.value = SyncProgress.DownloadingContent
            val downloaded = downloadPendingContent(contentLimit)
            outcome = SyncOutcome(pushed, pulled, downloaded)
            val state = dao.syncState() ?: SyncState()
            dao.upsert(state.copy(lastSyncedAt = System.currentTimeMillis(), lastError = null))
        } catch (e: ApiError) {
            outcome = outcome.copy(error = e)
            val state = dao.syncState() ?: SyncState()
            dao.upsert(state.copy(lastError = e.message))
        } finally {
            lastOutcome = outcome
            _progress.value = SyncProgress.Idle
            running.unlock()
        }
        return outcome
    }

    /**
     * Replays the outbox in order. Stops at the first transient failure so
     * dependent changes keep their order. Each change is read fresh: an
     * upload earlier in the queue can remap the ids later ones point at.
     */
    suspend fun push(): Int {
        val client = client()
        var pushed = 0
        var after = 0L
        while (true) {
            val change = dao.nextPendingChange(after) ?: break
            after = change.seq
            try {
                perform(change, client)
                dao.deletePendingChange(change.seq)
                pushed++
            } catch (e: ApiError) {
                val failed = change.copy(attempts = change.attempts + 1, lastError = e.message)
                if (e.isTransient) {
                    dao.update(failed)
                    throw e
                }
                // Rejected for good (gone, invalid): drop it rather than block
                // everything behind it.
                if (e == ApiError.NotFound || failed.attempts >= 3) {
                    dao.deletePendingChange(change.seq)
                } else {
                    dao.update(failed)
                }
                if (e == ApiError.Unauthorized || e == ApiError.NotSignedIn) throw e
            }
        }
        return pushed
    }

    private suspend fun perform(change: PendingChange, client: ApiClient) {
        when (change.kind) {
            ChangeKind.SaveArticle -> {
                val input = change.decode<SaveArticleInput>() ?: return
                val dto = client.saveArticle(input)
                db.withTransaction { merge.replaceLocalArticle(change.targetId, dto) }
            }
            ChangeKind.PatchArticle -> {
                val patch = change.decode<ArticlePatch>()?.takeUnless { it.isEmpty } ?: return
                // The save ahead of it failed for good; nothing to patch.
                if (isLocalId(change.targetId)) return
                val dto = client.updateArticle(change.targetId, patch)
                db.withTransaction { dao.article(dto.id)?.let { dao.upsert(it.applying(dto)) } }
            }
            ChangeKind.DeleteArticle -> client.deleteArticle(change.targetId)
            ChangeKind.CreateHighlight -> {
                val input = change.decode<HighlightInput>() ?: return
                val articleId = change.articleId ?: return
                if (isLocalId(articleId)) return
                val dto = client.createHighlight(articleId, input)
                db.withTransaction { merge.replaceLocalHighlight(change.targetId, dto) }
            }
            ChangeKind.UpdateHighlight -> {
                val input = change.decode<HighlightInput>() ?: return
                if (isLocalId(change.targetId)) return
                val dto = client.updateHighlight(change.targetId, input)
                db.withTransaction { dao.highlight(dto.id)?.let { dao.upsert(it.applying(dto)) } }
            }
            ChangeKind.DeleteHighlight -> client.deleteHighlight(change.targetId)
        }
    }

    suspend fun pull(first: Boolean = false): Int {
        val client = client()
        var cursor = dao.syncState()?.cursor
        var pulled = 0
        var articles = 0
        var more = false
        do {
            val response = client.sync(cursor)
            db.withTransaction {
                merge.apply(response)
                val state = dao.syncState() ?: SyncState()
                dao.upsert(state.copy(cursor = response.cursor))
            }
            pulled += response.articles.size + response.highlights.size + response.deletions.size
            articles += response.articles.size
            cursor = response.cursor
            more = more || response.hasMore
            _progress.value = SyncProgress.Pulling(articles, first, more)
        } while (response.hasMore)
        return pulled
    }

    /** Bodies (and images) for ready articles that have none or whose content changed; unread first. */
    suspend fun downloadPendingContent(limit: Int): Int {
        var downloaded = 0
        for (article in dao.readyArticles().filter { it.needsContentDownload }.take(limit)) {
            try {
                downloadContent(article.id, waitForImages = true)
                downloaded++
            } catch (e: ApiError) {
                if (e.isTransient) throw e
            }
        }
        return downloaded
    }

    /**
     * One article's body and highlights. The text is stored first so the
     * reader can open; images follow.
     */
    suspend fun downloadContent(articleId: String, waitForImages: Boolean = false) {
        val dto = client().article(articleId)
        val html = dto.contentHtml ?: return
        storage.writeContent(html, articleId)
        db.withTransaction {
            merge.upsert(dto)
            dao.article(articleId)?.let {
                dao.upsert(it.copy(downloadedContentVersion = dto.contentVersion ?: "unversioned", imagesDownloaded = false))
            }
        }
        if (waitForImages) downloadImages(articleId, html)
    }

    suspend fun downloadImages(articleId: String, html: String) {
        val client = client()
        val manifest = storage.imageManifest(articleId)
        val article = dao.article(articleId)
        val urls = (ArticleStorage.imageUrls(html) + listOfNotNull(article?.leadImageUrl))
            .distinct()
            .filterNot { it in manifest }
        val gate = Semaphore(4)
        val results = coroutineScope {
            urls.map { url ->
                async {
                    gate.withPermit {
                        try {
                            storage.writeImage(client.download(url), url, articleId)
                            true
                        } catch (e: CancellationException) {
                            throw e
                        } catch (_: Exception) {
                            false
                        }
                    }
                }
            }.awaitAll()
        }
        dao.article(articleId)?.let { dao.upsert(it.copy(imagesDownloaded = results.all { ok -> ok })) }
    }

    /** Room refuses [TexthyperDatabase.clearAllTables] on the main thread, where sign-out calls this. */
    suspend fun resetLocalData() = withContext(Dispatchers.IO) {
        db.clearAllTables()
        storage.deleteAll()
    }
}
