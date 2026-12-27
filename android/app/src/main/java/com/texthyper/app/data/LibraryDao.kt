package com.texthyper.app.data

import androidx.room.Dao
import androidx.room.Delete
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.RawQuery
import androidx.room.Upsert
import androidx.sqlite.db.SupportSQLiteQuery
import kotlinx.coroutines.flow.Flow

@Dao
interface LibraryDao {
    // Articles

    @Query("SELECT * FROM articles WHERE id = :id")
    suspend fun article(id: String): Article?

    @Query("SELECT * FROM articles WHERE id = :id")
    fun observeArticle(id: String): Flow<Article?>

    @Query("SELECT * FROM articles WHERE url = :url LIMIT 1")
    suspend fun articleByUrl(url: String): Article?

    @Query("SELECT * FROM articles WHERE url = :url LIMIT 1")
    fun observeArticleByUrl(url: String): Flow<Article?>

    /** One window of a section's list; see [ArticleListQuery]. Never the whole library. */
    @RawQuery(observedEntities = [Article::class])
    fun observeArticles(query: SupportSQLiteQuery): Flow<List<Article>>

    @Query("SELECT * FROM articles WHERE id IN (:ids)")
    suspend fun articles(ids: Collection<String>): List<Article>

    @Query(
        "SELECT COALESCE(SUM(archived = 0), 0) AS home, COALESCE(SUM(liked), 0) AS liked, " +
            "COALESCE(SUM(archived), 0) AS archive FROM articles",
    )
    fun observeSectionCounts(): Flow<SectionCounts>

    /** Whether nothing was saved yet: starter articles come with the account. */
    @Query("SELECT NOT EXISTS (SELECT 1 FROM articles WHERE NOT isStarter)")
    fun observeNothingSaved(): Flow<Boolean>

    @Query("SELECT folderId AS id, COUNT(*) AS count FROM articles WHERE folderId IS NOT NULL GROUP BY folderId")
    fun observeFolderCounts(): Flow<List<FolderCount>>

    /** The stored tag lists of tagged articles, as JSON; tallied by [libraryCounts]. */
    @Query("SELECT tags FROM articles WHERE tags != '[]'")
    fun observeTagLists(): Flow<List<String>>

    @Query("SELECT * FROM articles WHERE status = 'ready' ORDER BY archived ASC, savedAt DESC LIMIT 500")
    suspend fun readyArticles(): List<Article>

    /** Saved on the server but still being extracted there. */
    @Query("SELECT COUNT(*) FROM articles WHERE status = 'pending' AND id NOT LIKE 'local-%'")
    suspend fun extractingCount(): Int

    @Upsert
    suspend fun upsert(article: Article)

    @Delete
    suspend fun delete(article: Article)

    @Query("DELETE FROM articles WHERE id = :id")
    suspend fun deleteArticle(id: String)

    @Query("UPDATE articles SET folderId = NULL WHERE folderId = :folderId")
    suspend fun clearFolder(folderId: String)

    @Query("UPDATE articles SET highlightCount = (SELECT COUNT(*) FROM highlights WHERE articleId = :id) WHERE id = :id")
    suspend fun recountHighlights(id: String)

    // Highlights

    @Query("SELECT * FROM highlights WHERE id = :id")
    suspend fun highlight(id: String): Highlight?

    @Query("SELECT * FROM highlights WHERE articleId = :articleId ORDER BY positionStart")
    suspend fun highlights(articleId: String): List<Highlight>

    @Query("SELECT * FROM highlights WHERE articleId = :articleId ORDER BY positionStart")
    fun observeHighlights(articleId: String): Flow<List<Highlight>>

    @Query(
        "SELECT h.*, a.title AS articleTitle FROM highlights h LEFT JOIN articles a ON a.id = h.articleId " +
            "WHERE h.comment IS NOT NULL AND h.comment != '' ORDER BY h.updatedAt DESC",
    )
    fun observeNotes(): Flow<List<Note>>

    @Query("SELECT COUNT(*) FROM highlights WHERE comment IS NOT NULL AND comment != ''")
    fun observeNoteCount(): Flow<Int>

    @Upsert
    suspend fun upsert(highlight: Highlight)

    @Query("DELETE FROM highlights WHERE id = :id")
    suspend fun deleteHighlight(id: String)

    @Query("UPDATE highlights SET articleId = :newId WHERE articleId = :oldId")
    suspend fun moveHighlights(oldId: String, newId: String)

    // Folders and tags

    @Query("SELECT * FROM folders WHERE id = :id")
    suspend fun folder(id: String): Folder?

    @Query("SELECT * FROM folders ORDER BY position, name")
    fun observeFolders(): Flow<List<Folder>>

    @Upsert
    suspend fun upsert(folder: Folder)

    @Query("DELETE FROM folders WHERE id = :id")
    suspend fun deleteFolder(id: String)

    @Query("SELECT * FROM tags WHERE `key` = :key")
    suspend fun tag(key: String): Tag?

    @Query("SELECT * FROM tags ORDER BY name COLLATE NOCASE")
    fun observeTags(): Flow<List<Tag>>

    @Upsert
    suspend fun upsert(tag: Tag)

    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun insertIfMissing(tag: Tag)

    @Query("DELETE FROM tags WHERE `key` = :key")
    suspend fun deleteTag(key: String)

    // Outbox

    @Query("SELECT * FROM pending_changes ORDER BY seq")
    suspend fun pendingChanges(): List<PendingChange>

    @Query("SELECT * FROM pending_changes WHERE seq > :after ORDER BY seq LIMIT 1")
    suspend fun nextPendingChange(after: Long): PendingChange?

    @Query("SELECT COUNT(*) FROM pending_changes")
    fun observePendingCount(): Flow<Int>

    @Query("SELECT * FROM pending_changes WHERE targetId = :targetId ORDER BY seq")
    suspend fun pendingChanges(targetId: String): List<PendingChange>

    @Insert
    suspend fun insert(change: PendingChange): Long

    @Upsert
    suspend fun update(change: PendingChange)

    @Query("DELETE FROM pending_changes WHERE seq = :seq")
    suspend fun deletePendingChange(seq: Long)

    @Query("UPDATE pending_changes SET targetId = :newId WHERE targetId = :oldId")
    suspend fun retargetPendingChanges(oldId: String, newId: String)

    @Query("UPDATE pending_changes SET articleId = :newId WHERE articleId = :oldId")
    suspend fun reparentPendingChanges(oldId: String, newId: String)

    // Sync state

    @Query("SELECT * FROM sync_state WHERE id = 1")
    suspend fun syncState(): SyncState?

    @Query("SELECT * FROM sync_state WHERE id = 1")
    fun observeSyncState(): Flow<SyncState?>

    @Upsert
    suspend fun upsert(state: SyncState)
}
