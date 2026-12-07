package com.texthyper.app.ui.library

import com.texthyper.app.data.ArticleFilter
import com.texthyper.app.data.ArticleOrder

sealed interface Section {
    val title: String

    data object Home : Section { override val title = "Home" }
    data object Liked : Section { override val title = "Liked" }
    data object Archive : Section { override val title = "Archive" }
    data object Notes : Section { override val title = "Notes" }
    data class InFolder(val id: String, val name: String) : Section { override val title get() = name }
    data class Tagged(val name: String) : Section { override val title get() = "#$name" }

    /** The articles this section lists; Notes lists highlights instead. */
    val filter: ArticleFilter?
        get() = when (this) {
            Home -> ArticleFilter.Home
            Liked -> ArticleFilter.Liked
            Archive -> ArticleFilter.Archive
            Notes -> null
            is InFolder -> ArticleFilter.InFolder(id)
            is Tagged -> ArticleFilter.Tagged(name)
        }

    val key: String
        get() = when (this) {
            Home -> "home"
            Liked -> "liked"
            Archive -> "archive"
            Notes -> "notes"
            is InFolder -> "folder:$id"
            is Tagged -> "tag:$name"
        }
}

enum class Sort(val label: String, val order: ArticleOrder) {
    Newest("Newest", ArticleOrder.Newest),
    Oldest("Oldest", ArticleOrder.Oldest),
    Longest("Longest", ArticleOrder.Longest),
    Shortest("Shortest", ArticleOrder.Shortest),
}
