package com.texthyper.app.data

import androidx.room.Embedded
import com.texthyper.app.api.ApiJson
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.conflate
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.map
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer

data class SectionCounts(val home: Int, val liked: Int, val archive: Int)

data class FolderCount(val id: String, val count: Int)

/** A highlight with a note, and the title of the article it is in. */
data class Note(@Embedded val highlight: Highlight, val articleTitle: String?)

/** What the sections drawer shows next to each section. */
data class LibraryCounts(
    val home: Int = 0,
    val liked: Int = 0,
    val archive: Int = 0,
    val notes: Int = 0,
    val folders: Map<String, Int> = emptyMap(),
    /** By lowercased tag name. */
    val tags: Map<String, Int> = emptyMap(),
)

/**
 * Counted by the database, off the main thread, so a large library costs the
 * drawer nothing: it never holds the articles themselves.
 */
fun LibraryDao.libraryCounts(): Flow<LibraryCounts> =
    combine(
        observeSectionCounts(),
        observeFolderCounts(),
        observeTagLists().map(::tally),
        observeNoteCount(),
    ) { sections, folders, tags, notes ->
        LibraryCounts(sections.home, sections.liked, sections.archive, notes, folders.associate { it.id to it.count }, tags)
    }.conflate().flowOn(Dispatchers.Default)

private val tagList = ListSerializer(String.serializer())

private fun tally(lists: List<String>): Map<String, Int> {
    val counts = HashMap<String, Int>()
    for (json in lists) {
        val names = runCatching { ApiJson.decodeFromString(tagList, json) }.getOrNull() ?: continue
        names.mapTo(HashSet()) { it.lowercase() }.forEach { counts.merge(it, 1, Int::plus) }
    }
    return counts
}
