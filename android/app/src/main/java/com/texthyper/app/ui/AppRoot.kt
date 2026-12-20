package com.texthyper.app.ui

import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalDrawerSheet
import androidx.compose.material3.ModalNavigationDrawer
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.VerticalDivider
import androidx.compose.material3.rememberDrawerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import com.texthyper.app.AppContainer
import com.texthyper.app.BuildConfig
import com.texthyper.app.api.PromptEvent
import com.texthyper.app.data.Folder
import com.texthyper.app.ui.library.ArchivedFromReader
import com.texthyper.app.ui.library.LibraryPane
import com.texthyper.app.ui.library.Section
import com.texthyper.app.ui.library.SectionsDrawer
import com.texthyper.app.ui.reader.ReaderScreen
import com.texthyper.app.ui.settings.SettingsScreen
import com.texthyper.app.ui.signin.SignInScreen
import com.texthyper.app.ui.whatsnew.WhatsNew
import com.texthyper.app.ui.whatsnew.WhatsNewScreen
import kotlinx.coroutines.launch

@Composable
fun AppRoot(container: AppContainer, showWhatsNew: Boolean = false) {
    val account by container.session.account.collectAsStateWithLifecycle()
    if (account == null) {
        SignInScreen(container)
        return
    }

    var showingWhatsNew by rememberSaveable { mutableStateOf(showWhatsNew) }
    if (showingWhatsNew) {
        WhatsNewScreen(
            release = WhatsNew.release,
            asksForReview = WhatsNew.asksForReview(container.whatsNew.reviewRatedAt),
            store = container.whatsNew,
            record = { prompt, name ->
                container.scope.launch {
                    runCatching { container.api.recordPromptEvent(PromptEvent(prompt, name, BuildConfig.VERSION_NAME)) }
                }
            },
            onDismiss = { showingWhatsNew = false },
        )
    }

    var sectionKey by rememberSaveable { mutableStateOf(Section.Home.key) }
    val folders by container.db.library().observeFolders().collectAsStateWithLifecycle(initialValue = emptyList())
    val section = sectionFor(sectionKey, folders)
    val select: (Section) -> Unit = { sectionKey = it.key }

    BoxWithConstraints(Modifier.fillMaxSize()) {
        if (maxWidth >= 840.dp) {
            WideLayout(container, section, select)
        } else {
            CompactLayout(container, section, select)
        }
    }
}

private fun sectionFor(key: String, folders: List<Folder>): Section = when {
    key == Section.Liked.key -> Section.Liked
    key == Section.Archive.key -> Section.Archive
    key == Section.Notes.key -> Section.Notes
    key.startsWith("folder:") -> folders.firstOrNull { it.id == key.removePrefix("folder:") }
        ?.let { Section.InFolder(it.id, it.name) } ?: Section.Home
    key.startsWith("tag:") -> Section.Tagged(key.removePrefix("tag:"))
    else -> Section.Home
}

/** Phones and folded foldables: library, reader and settings are separate screens. */
@Composable
private fun CompactLayout(container: AppContainer, section: Section, onSelect: (Section) -> Unit) {
    val nav = rememberNavController()
    var archived by remember { mutableStateOf<ArchivedFromReader?>(null) }
    NavHost(nav, startDestination = "library") {
        composable("library") {
            val drawer = rememberDrawerState(DrawerValue.Closed)
            val scope = rememberCoroutineScope()
            ModalNavigationDrawer(
                drawerState = drawer,
                drawerContent = {
                    ModalDrawerSheet {
                        SectionsDrawer(
                            container = container,
                            selected = section,
                            onSelect = {
                                onSelect(it)
                                scope.launch { drawer.close() }
                            },
                            onSettings = {
                                scope.launch { drawer.close() }
                                nav.navigate("settings")
                            },
                        )
                    }
                },
            ) {
                LibraryPane(
                    container = container,
                    section = section,
                    activeArticleId = null,
                    archived = archived,
                    onMenu = { scope.launch { drawer.open() } },
                    onOpenArticle = { id, highlight ->
                        nav.navigate("reader/${Uri.encode(id)}" + (highlight?.let { "?highlight=${Uri.encode(it)}" } ?: ""))
                    },
                )
            }
        }
        composable(
            "reader/{id}?highlight={highlight}",
            arguments = listOf(
                navArgument("id") { type = NavType.StringType },
                navArgument("highlight") { type = NavType.StringType; nullable = true; defaultValue = null },
            ),
        ) { entry ->
            val id = entry.arguments?.getString("id").orEmpty()
            ReaderScreen(
                container = container,
                articleId = id,
                scrollToHighlight = entry.arguments?.getString("highlight"),
                onBack = { nav.popBackStack() },
                onDeleted = { nav.popBackStack() },
                onArchived = {
                    archived = ArchivedFromReader(id)
                    nav.popBackStack()
                },
            )
        }
        composable("settings") {
            SettingsScreen(container, onBack = { nav.popBackStack() })
        }
    }
}

/** Tablets and unfolded foldables: sections, list and reader side by side. */
@Composable
private fun WideLayout(container: AppContainer, section: Section, onSelect: (Section) -> Unit) {
    var open by rememberSaveable { mutableStateOf<String?>(null) }
    var openHighlight by rememberSaveable { mutableStateOf<String?>(null) }
    var settings by rememberSaveable { mutableStateOf(false) }
    var archived by remember { mutableStateOf<ArchivedFromReader?>(null) }

    if (settings) {
        BackHandler { settings = false }
        SettingsScreen(container, onBack = { settings = false })
        return
    }

    Row(Modifier.fillMaxSize()) {
        Surface(color = MaterialTheme.colorScheme.surface, modifier = Modifier.width(260.dp).fillMaxHeight()) {
            SectionsDrawer(container, selected = section, onSelect = onSelect, onSettings = { settings = true }, modifier = Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Vertical + WindowInsetsSides.Start)))
        }
        VerticalDivider(color = MaterialTheme.colorScheme.outlineVariant)
        LibraryPane(
            container = container,
            section = section,
            activeArticleId = open,
            archived = archived,
            onMenu = null,
            onOpenArticle = { id, highlight ->
                open = id
                openHighlight = highlight
            },
            modifier = Modifier.width(380.dp).fillMaxHeight(),
        )
        VerticalDivider(color = MaterialTheme.colorScheme.outlineVariant)
        Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.Center) {
            val id = open
            if (id == null) {
                Text("Choose an article", style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            } else {
                key(id, openHighlight) {
                    ReaderScreen(
                        container = container,
                        articleId = id,
                        scrollToHighlight = openHighlight,
                        onBack = null,
                        onDeleted = { open = null },
                        onArchived = {
                            archived = ArchivedFromReader(id)
                            open = null
                        },
                    )
                }
            }
        }
    }
}
