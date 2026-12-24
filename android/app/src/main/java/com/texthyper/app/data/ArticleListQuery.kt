package com.texthyper.app.data

import androidx.sqlite.db.SimpleSQLiteQuery
import androidx.sqlite.db.SupportSQLiteQuery
import com.texthyper.app.api.ApiJson
import kotlinx.serialization.builtins.serializer

/** Which articles a list shows. Home is unread and not filed; folders hold unarchived articles, as on the web. */
sealed interface ArticleFilter {
    data object Home : ArticleFilter
    data object Liked : ArticleFilter
    data object Archive : ArticleFilter
    data class InFolder(val id: String) : ArticleFilter
    data class Tagged(val name: String) : ArticleFilter
}

enum class ArticleOrder { Newest, Oldest, Longest, Shortest }

/**
 * The article list as one query: the filter, the search and the order run in
 * SQLite, and only [limit] rows come back. The list asks for more as it
 * scrolls, so what a change to any article costs does not grow with the library.
 */
object ArticleListQuery {
    const val PAGE = 200

    // Article.readingMinutes, in SQL.
    private const val MINUTES =
        "CASE WHEN readingTime > 0 THEN readingTime WHEN wordCount > 0 THEN MAX(1, CAST(ROUND(wordCount / 230.0) AS INTEGER)) END"

    /**
     * [foundOnServer] are the articles the server's search found in the
     * article text, which this database doesn't hold; they count as matches
     * of [search] alongside the local ones.
     */
    fun build(
        filter: ArticleFilter,
        order: ArticleOrder,
        search: String,
        limit: Int,
        foundOnServer: List<String> = emptyList(),
    ): SupportSQLiteQuery {
        val where = ArrayList<String>()
        val args = ArrayList<Any>()
        when (filter) {
            ArticleFilter.Home -> where += "archived = 0 AND folderId IS NULL"
            ArticleFilter.Liked -> where += "liked = 1"
            ArticleFilter.Archive -> where += "archived = 1"
            is ArticleFilter.InFolder -> {
                where += "folderId = ? AND archived = 0"
                args += filter.id
            }
            is ArticleFilter.Tagged -> {
                // Tags are stored as a JSON array of names; match the quoted name.
                val names = caseVariants(filter.name)
                where += names.joinToString(" OR ", "(", ")") { "tags LIKE ? ESCAPE '\\'" }
                names.forEach { args += "%" + escapeLike(ApiJson.encodeToString(String.serializer(), it)) + "%" }
            }
        }
        val term = search.trim()
        if (term.isNotEmpty()) {
            val patterns = caseVariants(term).map { "%" + escapeLike(it) + "%" }
            val columns = listOf("title", "url", "excerpt", "author", "siteName")
            val local = columns.joinToString(" OR ") { column -> patterns.joinToString(" OR ") { "$column LIKE ? ESCAPE '\\'" } }
            columns.forEach { _ -> args.addAll(patterns) }
            if (foundOnServer.isEmpty()) {
                where += "($local)"
            } else {
                where += "($local OR id IN (${foundOnServer.joinToString(",") { "?" }}))"
                args.addAll(foundOnServer)
            }
        }
        val orderBy = when (order) {
            ArticleOrder.Newest -> "savedAt DESC"
            ArticleOrder.Oldest -> "savedAt ASC"
            ArticleOrder.Longest -> "COALESCE($MINUTES, 0) DESC, savedAt DESC"
            ArticleOrder.Shortest -> "$MINUTES IS NULL, $MINUTES ASC, savedAt DESC"
        }
        args += limit
        return SimpleSQLiteQuery("SELECT * FROM articles WHERE ${where.joinToString(" AND ")} ORDER BY $orderBy LIMIT ?", args.toTypedArray())
    }

    /**
     * SQLite's LIKE ignores case for ASCII letters only. For anything else
     * ("über", "Écologie") also try the usual spellings: lower, upper, capitalized.
     */
    private fun caseVariants(text: String): List<String> =
        if (text.all { it.code < 128 }) {
            listOf(text)
        } else {
            val lower = text.lowercase()
            listOf(text, lower, text.uppercase(), lower.replaceFirstChar { it.titlecase() }).distinct()
        }

    private fun escapeLike(text: String) = text.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
}
