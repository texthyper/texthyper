package com.texthyper.app.data

import com.texthyper.app.FakeServer
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

class ArticleListQueryTest : DatabaseTest() {
    private var clock = 1_000L

    private suspend fun add(
        id: String,
        title: String = "Article $id",
        liked: Boolean = false,
        archived: Boolean = false,
        folderId: String? = null,
        tags: List<String> = emptyList(),
        readingTime: Int? = null,
        wordCount: Int? = null,
        excerpt: String? = null,
    ) {
        clock += 1_000
        dao.upsert(
            Article(
                id = id, url = "https://example.com/$id", title = title, liked = liked, archived = archived, folderId = folderId,
                tags = tags, readingTime = readingTime, wordCount = wordCount, excerpt = excerpt,
                savedAt = clock, createdAt = clock, updatedAt = clock,
            ),
        )
    }

    private suspend fun ids(
        filter: ArticleFilter = ArticleFilter.Home,
        order: ArticleOrder = ArticleOrder.Newest,
        search: String = "",
        limit: Int = ArticleListQuery.PAGE,
        foundOnServer: List<String> = emptyList(),
    ) = dao.observeArticles(ArticleListQuery.build(filter, order, search, limit, foundOnServer)).first().map { it.id }

    @Test
    fun eachSectionListsItsOwnArticles() = runTest {
        add("home")
        add("liked", liked = true)
        add("archived", archived = true, liked = true)
        add("filed", folderId = "f1")
        add("filed-archived", folderId = "f1", archived = true)

        assertEquals(listOf("filed", "liked", "home"), ids(ArticleFilter.Home))
        assertEquals(listOf("archived", "liked"), ids(ArticleFilter.Liked))
        assertEquals(listOf("filed-archived", "archived"), ids(ArticleFilter.Archive))
        assertEquals(listOf("filed-archived", "filed"), ids(ArticleFilter.InFolder("f1")))
    }

    @Test
    fun aTagMatchesWholeNamesWhateverTheirCase() = runTest {
        add("one", tags = listOf("Design", "long reads"))
        add("two", tags = listOf("designers"))
        add("three", tags = listOf("100%"))
        add("four", tags = listOf("1000"))

        assertEquals(listOf("one"), ids(ArticleFilter.Tagged("design")))
        assertEquals(listOf("one"), ids(ArticleFilter.Tagged("long reads")))
        assertEquals(listOf("three"), ids(ArticleFilter.Tagged("100%")))
    }

    @Test
    fun searchLooksInTitleExcerptAndAddress() = runTest {
        add("a", title = "On Walking")
        add("b", excerpt = "A long walk home")
        add("c", title = "Unrelated")
        add("walker")
        add("d", title = "50% off")
        add("e", title = "500 days")

        assertEquals(listOf("walker", "b", "a"), ids(search = " walk "))
        assertEquals(listOf("d"), ids(search = "50%"))
    }

    @Test
    fun aWordFromTheArticleTextIsFoundThroughTheServer() = runTest {
        val server = FakeServer()
        val reading = server.addArticle("Reading", html = "<p>Homer and Aeschylus in the Greek.</p>")
        val other = server.addArticle("Sounds", html = "<p>The whistle of the locomotive.</p>")
        listOf(reading, other).forEach { add(it.id, title = it.title.orEmpty()) }
        add("filed", title = "On Aeschylus", folderId = "f1")
        add("archived", archived = true)

        // The text isn't on the phone: the local search alone finds only the title.
        assertEquals(listOf("filed"), ids(search = "aeschylus"))

        val found = server.search("aeschylus").map { it.id }
                // Local matches stay, and the section still applies.
        assertEquals(listOf(other.id, reading.id), ids(search = "sounds", foundOnServer = found))
        assertEquals(listOf("filed"), ids(ArticleFilter.InFolder("f1"), search = "aeschylus", foundOnServer = found + "archived"))
        assertEquals(listOf("filed", reading.id), ids(search = "aeschylus", foundOnServer = found))
    }

    @Test
    fun accentedLettersMatchWhateverTheirCase() = runTest {
        add("a", title = "Über uns", tags = listOf("Écologie"))
        add("b", title = "Unrelated")

        assertEquals(listOf("a"), ids(search = "über"))
        assertEquals(listOf("a"), ids(ArticleFilter.Tagged("écologie")))
    }

    @Test
    fun sortsByLengthWithUnknownLengthsLast() = runTest {
        add("short", readingTime = 2)
        add("unknown")
        add("long", wordCount = 4_600)
        add("medium", readingTime = 9)

        assertEquals(listOf("long", "medium", "short", "unknown"), ids(order = ArticleOrder.Longest))
        assertEquals(listOf("short", "medium", "long", "unknown"), ids(order = ArticleOrder.Shortest))
        assertEquals(listOf("short", "unknown", "long", "medium"), ids(order = ArticleOrder.Oldest))
    }

    @Test
    fun returnsNoMoreThanTheWindow() = runTest {
        repeat(30) { add("n$it") }
        assertEquals(listOf("n29", "n28", "n27"), ids(limit = 3))
        assertEquals(30, ids(limit = 200).size)
    }

    @Test
    fun countsEverySectionWithoutLoadingTheArticles() = runTest {
        add("home", tags = listOf("Design"))
        add("liked", liked = true, tags = listOf("design", "Essays"))
        add("archived", archived = true, liked = true)
        add("filed", folderId = "f1")
        add("filed-archived", folderId = "f1", archived = true)
        dao.upsert(note("n1", "home", comment = "Remember this"))
        dao.upsert(note("n2", "home", comment = null))

        val counts = dao.libraryCounts().first()
        assertEquals(LibraryCounts(home = 3, liked = 2, archive = 2, notes = 1, folders = mapOf("f1" to 2), tags = mapOf("design" to 2, "essays" to 1)), counts)
    }

    @Test
    fun anEmptyLibraryCountsZero() = runTest {
        assertEquals(LibraryCounts(), dao.libraryCounts().first())
    }

    @Test
    fun notesCarryTheirArticlesTitle() = runTest {
        add("a", title = "On Walking")
        dao.upsert(note("n1", "a", comment = "Remember this"))
        dao.upsert(note("n2", "gone", comment = "Orphan"))
        dao.upsert(note("n3", "a", comment = null))

        assertEquals(listOf("n2" to null, "n1" to "On Walking"), dao.observeNotes().first().map { it.highlight.id to it.articleTitle })
    }

    private fun note(id: String, articleId: String, comment: String?): Highlight {
        clock += 1_000
        return Highlight(
            id = id, articleId = articleId, quoteExact = "quote", quotePrefix = "", quoteSuffix = "",
            positionStart = 0, positionEnd = 5, contentVersion = "v1", comment = comment, createdAt = clock, updatedAt = clock,
        )
    }
}
