package com.texthyper.app.ui.library

import android.content.Intent
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Sort
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.Archive
import androidx.compose.material.icons.outlined.Checklist
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.DriveFileMove
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.FavoriteBorder
import androidx.compose.material.icons.outlined.Flag
import androidx.compose.material.icons.outlined.Menu
import androidx.compose.material.icons.outlined.OpenInBrowser
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.outlined.Sell
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material.icons.outlined.Unarchive
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.texthyper.app.AppContainer
import com.texthyper.app.api.ApiError
import com.texthyper.app.api.ArticlePatch
import com.texthyper.app.api.FolderChange
import com.texthyper.app.api.SaveArticleInput
import com.texthyper.app.data.Article
import com.texthyper.app.data.isLocalId
import com.texthyper.app.ui.notes.NotesList
import com.texthyper.app.ui.theme.BrandColors
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.material.icons.outlined.CloudOff
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Surface
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.snapshotFlow
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.texthyper.app.data.ArticleListQuery
import com.texthyper.app.data.SyncProgress
import com.texthyper.app.data.SyncState
import java.io.IOException
import java.text.NumberFormat
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

private sealed interface Organize {
    data class Move(val ids: Set<String>) : Organize
    data class Tags(val ids: Set<String>) : Organize
}

/** An article archived from the reader, which went back to the list: the list says so once, with Undo. */
class ArchivedFromReader(val articleId: String) {
    var shown = false
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LibraryPane(
    container: AppContainer,
    section: Section,
    activeArticleId: String?,
    archived: ArchivedFromReader?,
    onMenu: (() -> Unit)?,
    onOpenArticle: (articleId: String, highlightId: String?) -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val dao = container.db.library()
    val folders by dao.observeFolders().collectAsStateWithLifecycle(initialValue = emptyList())
    val tags by dao.observeTags().collectAsStateWithLifecycle(initialValue = emptyList())
    val snackbar = remember { SnackbarHostState() }

    var sort by remember { mutableStateOf(runCatching { Sort.valueOf(container.preferences.sort) }.getOrDefault(Sort.Newest)) }
    var searching by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var selection by remember(section.key) { mutableStateOf(emptySet<String>()) }
    var selecting by remember(section.key) { mutableStateOf(false) }
    var refreshing by remember { mutableStateOf(false) }
    var addingLink by remember { mutableStateOf(false) }
    var editingTitle by remember { mutableStateOf<Article?>(null) }
    var organize by remember { mutableStateOf<Organize?>(null) }
    var reporting by remember { mutableStateOf<String?>(null) }
    var sortMenu by remember { mutableStateOf(false) }
    val searchFocus = remember { FocusRequester() }

    // Only a window of the section is loaded; it grows as the list nears its end.
    var limit by remember(section.key, sort, query) { mutableIntStateOf(ArticleListQuery.PAGE) }
    var articles by remember(section.key) { mutableStateOf<List<Article>?>(null) }
    val listState = remember(section.key, sort, query) { LazyListState() }
    val lifecycleOwner = LocalLifecycleOwner.current
    // What the server's full-text search found for the query: the phone holds titles
    // and excerpts, not the article text. Empty when offline, and the search is then
    // the local one alone. The last answer stays while the next one is on its way,
    // so the list doesn't empty and refill at every letter, but only while the text
    // is the same search being typed: an answer to other words would show articles
    // that don't match.
    var foundOnServer by remember { mutableStateOf(emptyList<String>()) }
    var foundFor by remember { mutableStateOf("") }
    LaunchedEffect(query) {
        val term = query.trim()
        val continues = term.isNotEmpty() && foundFor.isNotEmpty() &&
            (term.startsWith(foundFor, ignoreCase = true) || foundFor.startsWith(term, ignoreCase = true))
        if (!continues) foundOnServer = emptyList()
        if (term.isEmpty()) return@LaunchedEffect
        delay(300)
        foundOnServer = try {
            container.api.search(term).map { it.id }
        } catch (_: ApiError) {
            emptyList()
        } catch (_: IOException) {
            // The connection dropped while the answer was being read.
            emptyList()
        }
        foundFor = term
    }
    LaunchedEffect(section.key, sort, query, limit, foundOnServer) {
        val filter = section.filter ?: return@LaunchedEffect
        lifecycleOwner.repeatOnLifecycle(Lifecycle.State.STARTED) {
            dao.observeArticles(ArticleListQuery.build(filter, sort.order, query, limit, foundOnServer)).collect { articles = it }
        }
    }
    val visible = articles.orEmpty()
    LaunchedEffect(listState, limit) {
        snapshotFlow { (articles?.size ?: 0) to (listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0) }
            .first { (loaded, lastShown) -> loaded >= limit && lastShown >= limit - ArticleListQuery.PAGE / 4 }
        limit += ArticleListQuery.PAGE
    }

    val syncState by dao.observeSyncState().collectAsStateWithLifecycle(initialValue = null)
    val progress by container.syncEngine.progress.collectAsStateWithLifecycle()
    val pulling = progress as? SyncProgress.Pulling
    // Nothing has come in yet, and nothing has gone wrong: the library is on its way.
    val firstSync = pulling?.first == true || (syncState?.lastSyncedAt == null && syncState?.lastError == null)

    fun patch(ids: Collection<String>, patch: ArticlePatch) = scope.launch {
        ids.forEach { container.changes.patch(it, patch) }
        container.requestSync()
    }

    fun delete(ids: Collection<String>) = scope.launch {
        ids.forEach { container.changes.delete(it) }
        container.requestSync()
        snackbar.showSnackbar(if (ids.size == 1) "Deleted" else "Deleted ${ids.size} articles")
    }

    LaunchedEffect(archived) {
        val event = archived?.takeUnless { it.shown } ?: return@LaunchedEffect
        event.shown = true
        val result = snackbar.showSnackbar("Archived", actionLabel = "Undo", duration = SnackbarDuration.Short)
        if (result == SnackbarResult.ActionPerformed) patch(listOf(event.articleId), ArticlePatch(archived = false))
    }

    fun endSelection() {
        selecting = false
        selection = emptySet()
    }

    // Back ends the search or the selection before it leaves the app.
    BackHandler(enabled = searching && !selecting) {
        searching = false
        query = ""
    }
    BackHandler(enabled = selecting, onBack = ::endSelection)

    Scaffold(
        modifier = modifier,
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            if (selecting) {
                TopAppBar(
                    title = { Text("${selection.size} selected") },
                    navigationIcon = { IconButton(onClick = ::endSelection) { Icon(Icons.Outlined.Close, contentDescription = "Done") } },
                    actions = {
                        val chosen = visible.filter { it.id in selection }
                        val archive = chosen.any { !it.archived }
                        IconButton(enabled = selection.isNotEmpty(), onClick = { patch(selection, ArticlePatch(liked = chosen.any { !it.liked })); endSelection() }) {
                            Icon(Icons.Outlined.FavoriteBorder, contentDescription = "Like")
                        }
                        IconButton(enabled = selection.isNotEmpty(), onClick = { patch(selection, ArticlePatch(archived = archive)); endSelection() }) {
                            Icon(if (archive) Icons.Outlined.Archive else Icons.Outlined.Unarchive, contentDescription = if (archive) "Archive" else "Move to Home")
                        }
                        IconButton(enabled = selection.isNotEmpty(), onClick = { organize = Organize.Move(selection) }) {
                            Icon(Icons.Outlined.DriveFileMove, contentDescription = "Move")
                        }
                        IconButton(enabled = selection.isNotEmpty(), onClick = { organize = Organize.Tags(selection) }) {
                            Icon(Icons.Outlined.Sell, contentDescription = "Tags")
                        }
                        IconButton(enabled = selection.isNotEmpty(), onClick = { delete(selection); endSelection() }) {
                            Icon(Icons.Outlined.Delete, contentDescription = "Delete")
                        }
                    },
                    colors = TopAppBarDefaults.topAppBarColors(containerColor = MaterialTheme.colorScheme.primaryContainer),
                )
            } else {
                TopAppBar(
                    title = {
                        if (searching) {
                            TextField(
                                value = query,
                                onValueChange = { query = it },
                                placeholder = { Text("Search ${section.title}") },
                                singleLine = true,
                                colors = TextFieldDefaults.colors(
                                    focusedContainerColor = Color.Transparent,
                                    unfocusedContainerColor = Color.Transparent,
                                    focusedIndicatorColor = Color.Transparent,
                                    unfocusedIndicatorColor = Color.Transparent,
                                ),
                                modifier = Modifier.fillMaxWidth().focusRequester(searchFocus).testTag("search-field"),
                            )
                            LaunchedEffect(Unit) { searchFocus.requestFocus() }
                        } else {
                            Text(section.title, style = MaterialTheme.typography.headlineSmall)
                        }
                    },
                    navigationIcon = {
                        if (onMenu != null) IconButton(onClick = onMenu) { Icon(Icons.Outlined.Menu, contentDescription = "Sections") }
                    },
                    actions = {
                        if (section != Section.Notes) {
                            IconButton(onClick = {
                                searching = !searching
                                if (!searching) query = ""
                            }) { Icon(if (searching) Icons.Outlined.Close else Icons.Outlined.Search, contentDescription = "Search") }
                            Box {
                                IconButton(onClick = { sortMenu = true }) { Icon(Icons.AutoMirrored.Filled.Sort, contentDescription = "Sort") }
                                DropdownMenu(expanded = sortMenu, onDismissRequest = { sortMenu = false }) {
                                    Sort.entries.forEach { option ->
                                        DropdownMenuItem(
                                            text = { Text(option.label) },
                                            trailingIcon = { if (option == sort) Text("✓") },
                                            onClick = {
                                                sort = option
                                                container.preferences.sort = option.name
                                                sortMenu = false
                                            },
                                        )
                                    }
                                }
                            }
                            IconButton(onClick = { selecting = true }) { Icon(Icons.Outlined.Checklist, contentDescription = "Select") }
                        }
                    },
                )
            }
        },
        bottomBar = { if (section != Section.Notes) SyncStatusBar(pulling, syncState) },
        floatingActionButton = {
            if (!selecting && section != Section.Notes) {
                FloatingActionButton(onClick = { addingLink = true }, containerColor = MaterialTheme.colorScheme.primary) {
                    Icon(Icons.Outlined.Add, contentDescription = "Add link")
                }
            }
        },
    ) { padding ->
        PullToRefreshBox(
            isRefreshing = refreshing,
            onRefresh = {
                scope.launch {
                    refreshing = true
                    val outcome = container.syncNow()
                    refreshing = false
                    outcome.error?.let { snackbar.showSnackbar(if (it == ApiError.Offline || it is ApiError.Unreachable) "${it.message}. Changes will sync later." else it.message.orEmpty()) }
                }
            },
            modifier = Modifier.fillMaxSize().padding(padding),
        ) {
            val nothingSaved by dao.observeNothingSaved().collectAsStateWithLifecycle(initialValue = false)
            val account by container.session.account.collectAsStateWithLifecycle()
            // Only once a sync has shown there are no saves, not while the library has yet to arrive.
            val importUrl = account?.importUrl?.takeIf { nothingSaved && syncState?.lastSyncedAt != null && section == Section.Home && query.isBlank() }
            var hidesSaveIntro by remember { mutableStateOf(container.preferences.hidesSaveIntro) }
            val showsSaveIntro = importUrl != null && !hidesSaveIntro && !selecting
            // It arrives after the articles, and the list would keep its place under it.
            LaunchedEffect(showsSaveIntro) {
                if (showsSaveIntro && listState.firstVisibleItemIndex <= 1) listState.scrollToItem(0)
            }
            if (section == Section.Notes) {
                NotesList(container, onOpen = onOpenArticle)
            } else if (articles != null && visible.isEmpty()) {
                if (firstSync && query.isBlank()) {
                    FirstSync(pulling?.articles ?: 0)
                } else {
                    EmptyState(section, query, importUrl)
                }
            } else {
                LazyColumn(Modifier.fillMaxSize().testTag("article-list"), state = listState) {
                    if (showsSaveIntro && importUrl != null) {
                        item(key = "save-intro") {
                            SaveIntro(importUrl, onDismiss = {
                                container.preferences.hidesSaveIntro = true
                                hidesSaveIntro = true
                            })
                        }
                    }
                    items(visible, key = { it.id }) { article ->
                        SwipeableRow(
                            article = article,
                            onLike = { patch(listOf(article.id), ArticlePatch(liked = !article.liked)) },
                            onArchive = {
                                patch(listOf(article.id), ArticlePatch(archived = !article.archived))
                                scope.launch {
                                    val result = snackbar.showSnackbar(
                                        if (article.archived) "Moved to Home" else "Archived",
                                        actionLabel = "Undo",
                                        duration = SnackbarDuration.Short,
                                    )
                                    if (result == SnackbarResult.ActionPerformed) {
                                        patch(listOf(article.id), ArticlePatch(archived = article.archived))
                                    }
                                }
                            },
                        ) {
                            ArticleWithMenu(
                                article = article,
                                container = container,
                                selecting = selecting,
                                selected = article.id in selection,
                                active = article.id == activeArticleId,
                                onOpen = {
                                    if (selecting) {
                                        selection = if (article.id in selection) selection - article.id else selection + article.id
                                    } else {
                                        onOpenArticle(article.id, null)
                                    }
                                },
                                onSelect = {
                                    selecting = true
                                    selection = selection + article.id
                                },
                                onPatch = { patch(listOf(article.id), it) },
                                onMove = { organize = Organize.Move(setOf(article.id)) },
                                onTags = { organize = Organize.Tags(setOf(article.id)) },
                                onEditTitle = { editingTitle = article },
                                onDelete = { delete(listOf(article.id)) },
                                onShare = {
                                    val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                                        .putExtra(Intent.EXTRA_TEXT, article.url).putExtra(Intent.EXTRA_SUBJECT, article.title)
                                    context.startActivity(Intent.createChooser(send, null))
                                },
                                onOpenOriginal = { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(article.url))) },
                                onReport = { reporting = article.id },
                            )
                        }
                        HorizontalDivider(Modifier.padding(start = 20.dp), color = MaterialTheme.colorScheme.outlineVariant)
                    }
                }
            }
        }
    }

    if (addingLink) {
        TextPrompt(
            title = "Save a link",
            label = "https://",
            confirm = "Save",
            keyboardType = KeyboardType.Uri,
            onConfirm = { url ->
                addingLink = false
                scope.launch {
                    val normalized = if (url.startsWith("http://") || url.startsWith("https://")) url else "https://$url"
                    container.changes.save(
                        SaveArticleInput(
                            url = normalized,
                            folderId = (section as? Section.InFolder)?.id,
                            tags = (section as? Section.Tagged)?.let { listOf(it.name) },
                        ),
                    )
                    container.requestSync(delayMillis = 0)
                }
            },
            onDismiss = { addingLink = false },
        )
    }

    editingTitle?.let { article ->
        EditTitlePrompt(
            current = article.title,
            onSave = { patch(listOf(article.id), ArticlePatch(title = it)) },
            onDismiss = { editingTitle = null },
        )
    }

    val action = organize
    // The articles being organized, read from the store: the list holds only a window.
    val chosen by produceState<List<Article>?>(null, action) {
        value = when (action) {
            is Organize.Move -> dao.articles(action.ids)
            is Organize.Tags -> dao.articles(action.ids)
            null -> null
        }
    }
    val organizing = chosen
    if (organizing != null) when (action) {
        is Organize.Move -> MoveSheet(
            folders = folders,
            currentFolderId = organizing.firstOrNull()?.folderId,
            onMove = { folderId ->
                organize = null
                patch(action.ids, ArticlePatch(folder = folderId?.let { FolderChange.MoveTo(it) } ?: FolderChange.Clear))
                endSelection()
            },
            onCreateFolder = { name ->
                organize = null
                scope.launch {
                    try {
                        val folder = container.api.createFolder(name)
                        container.db.library().upsert(com.texthyper.app.data.Folder(folder.id, folder.name, folder.position ?: 0))
                        action.ids.forEach { container.changes.patch(it, ArticlePatch(folder = FolderChange.MoveTo(folder.id))) }
                        container.requestSync()
                        endSelection()
                    } catch (e: ApiError) {
                        snackbar.showSnackbar(
                            when (e) {
                                ApiError.Offline -> "Creating a folder needs a connection."
                                is ApiError.Unreachable -> "${e.message}. Try creating the folder again later."
                                else -> e.message.orEmpty()
                            },
                        )
                    }
                }
            },
            onDismiss = { organize = null },
        )
        is Organize.Tags -> {
            val common = organizing.map { a -> a.tags.map(String::lowercase).toSet() }.reduceOrNull { acc, set -> acc intersect set }.orEmpty()
            TagsSheet(
                allTags = tags,
                initiallyChecked = common,
                onDone = { names ->
                    organize = null
                    scope.launch {
                        organizing.forEach { article ->
                            // Tags not shown as checked for every article were partial; keep them where they were.
                            val kept = article.tags.filter { it.lowercase() !in common }
                            val next = (kept + names).distinctBy { it.lowercase() }
                            if (next.map(String::lowercase).toSet() != article.tags.map(String::lowercase).toSet()) {
                                container.changes.patch(article.id, ArticlePatch(tags = next))
                            }
                        }
                        container.requestSync()
                    }
                    endSelection()
                },
            )
        }
        null -> Unit
    }

    reporting?.let { id -> ReportSheet(container.api, id, onDismiss = { reporting = null }) }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SwipeableRow(article: Article, onLike: () -> Unit, onArchive: () -> Unit, content: @Composable () -> Unit) {
    val state = rememberSwipeToDismissBoxState()
    val scope = rememberCoroutineScope()
    SwipeToDismissBox(
        state = state,
        onDismiss = { value ->
            when (value) {
                SwipeToDismissBoxValue.StartToEnd -> onLike()
                SwipeToDismissBoxValue.EndToStart -> onArchive()
                SwipeToDismissBoxValue.Settled -> Unit
            }
            scope.launch { state.snapTo(SwipeToDismissBoxValue.Settled) }
        },
        backgroundContent = {
            val direction = state.dismissDirection
            val (color, icon, label, alignment) = when (direction) {
                SwipeToDismissBoxValue.StartToEnd -> Quad(
                    BrandColors.like,
                    if (article.liked) Icons.Outlined.FavoriteBorder else Icons.Filled.Favorite,
                    if (article.liked) "Unlike" else "Like",
                    Alignment.CenterStart,
                )
                else -> Quad(
                    BrandColors.inkFill(),
                    if (article.archived) Icons.Outlined.Unarchive else Icons.Outlined.Archive,
                    if (article.archived) "Home" else "Archive",
                    Alignment.CenterEnd,
                )
            }
            Box(Modifier.fillMaxSize().background(color).padding(horizontal = 24.dp), contentAlignment = alignment) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(icon, contentDescription = null, tint = Color.White)
                    Text(label, color = Color.White, style = MaterialTheme.typography.labelLarge)
                }
            }
        },
    ) { content() }
}

private data class Quad<A, B, C, D>(val a: A, val b: B, val c: C, val d: D)

@Composable
private fun ArticleWithMenu(
    article: Article,
    container: AppContainer,
    selecting: Boolean,
    selected: Boolean,
    active: Boolean,
    onOpen: () -> Unit,
    onSelect: () -> Unit,
    onPatch: (ArticlePatch) -> Unit,
    onMove: () -> Unit,
    onTags: () -> Unit,
    onEditTitle: () -> Unit,
    onDelete: () -> Unit,
    onShare: () -> Unit,
    onOpenOriginal: () -> Unit,
    onReport: () -> Unit,
) {
    var menu by remember { mutableStateOf(false) }
    Box {
        ArticleRow(
            article = article,
            storage = container.storage,
            selecting = selecting,
            selected = selected,
            active = active,
            onClick = onOpen,
            onLongClick = { if (selecting) onSelect() else menu = true },
        )
        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            DropdownMenuItem(text = { Text(if (article.liked) "Unlike" else "Like") }, leadingIcon = { Icon(if (article.liked) Icons.Filled.Favorite else Icons.Outlined.FavoriteBorder, null) }, onClick = { menu = false; onPatch(ArticlePatch(liked = !article.liked)) })
            DropdownMenuItem(text = { Text(if (article.archived) "Move to Home" else "Archive") }, leadingIcon = { Icon(if (article.archived) Icons.Outlined.Unarchive else Icons.Outlined.Archive, null) }, onClick = { menu = false; onPatch(ArticlePatch(archived = !article.archived)) })
            DropdownMenuItem(text = { Text("Move to folder…") }, leadingIcon = { Icon(Icons.Outlined.DriveFileMove, null) }, onClick = { menu = false; onMove() })
            DropdownMenuItem(text = { Text("Tags…") }, leadingIcon = { Icon(Icons.Outlined.Sell, null) }, onClick = { menu = false; onTags() })
            // A local id changes once the save uploads, which would lose an edit still being typed.
            if (!isLocalId(article.id)) {
                DropdownMenuItem(text = { Text("Edit title…") }, leadingIcon = { Icon(Icons.Outlined.Edit, null) }, onClick = { menu = false; onEditTitle() })
            }
            DropdownMenuItem(text = { Text("Share link") }, leadingIcon = { Icon(Icons.Outlined.Share, null) }, onClick = { menu = false; onShare() })
            DropdownMenuItem(text = { Text("Open original") }, leadingIcon = { Icon(Icons.Outlined.OpenInBrowser, null) }, onClick = { menu = false; onOpenOriginal() })
            if (!isLocalId(article.id)) {
                DropdownMenuItem(text = { Text("Report a problem") }, leadingIcon = { Icon(Icons.Outlined.Flag, null) }, onClick = { menu = false; onReport() })
            }
            DropdownMenuItem(text = { Text("Select") }, leadingIcon = { Icon(Icons.Outlined.Checklist, null) }, onClick = { menu = false; onSelect() })
            HorizontalDivider()
            DropdownMenuItem(
                text = { Text("Delete", color = MaterialTheme.colorScheme.error) },
                leadingIcon = { Icon(Icons.Outlined.Delete, null, tint = MaterialTheme.colorScheme.error) },
                onClick = { menu = false; onDelete() },
            )
        }
    }
}

/** The line under the list, as in the iOS app: the library coming in, or why it couldn't sync. */
@Composable
private fun SyncStatusBar(pulling: SyncProgress.Pulling?, state: SyncState?) {
    val error = state?.lastError
    val text = when {
        pulling?.isLong == true -> when (pulling.articles) {
            0 -> "Syncing…"
            1 -> "Syncing… 1 article"
            else -> "Syncing… ${NumberFormat.getIntegerInstance().format(pulling.articles)} articles"
        }
        pulling != null || error == null -> return
        error == ApiError.Offline.message -> "Offline"
        else -> "Couldn't sync"
    }
    Surface(color = MaterialTheme.colorScheme.surfaceVariant) {
        Row(
            Modifier.fillMaxWidth().navigationBarsPadding().padding(vertical = 10.dp).testTag("sync-status"),
            horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (pulling != null) {
                CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp)
            } else {
                Icon(Icons.Outlined.CloudOff, contentDescription = null, modifier = Modifier.size(16.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Text(text, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun FirstSync(articles: Int) {
    Message(
        "Syncing your library",
        if (articles > 0) "${NumberFormat.getIntegerInstance().format(articles)} articles so far" else "Your articles will appear here in a moment.",
        Modifier.testTag("first-sync"),
    )
}

@Composable
private fun EmptyState(section: Section, query: String, importUrl: String? = null) {
    val context = LocalContext.current
    val (title, body) = when {
        query.isNotBlank() -> "No matches" to "Nothing in ${section.title} matches “$query”."
        section == Section.Home -> "Nothing to read" to "Save articles from your browser's share menu, the browser extension, or the + button."
        section == Section.Liked -> "No liked articles" to "Articles you like show up here."
        section == Section.Archive -> "Archive is empty" to "Archived articles are kept here, in full."
        else -> "Nothing here yet" to ""
    }
    if (importUrl == null) {
        Message(title, body)
    } else {
        Message(title, "$body\n\nComing from Pocket, Instapaper, or another app? Bring your library with you.") {
            OutlinedButton(
                onClick = { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(importUrl))) },
                modifier = Modifier.padding(top = 20.dp).testTag("import-library"),
            ) { Text("Import your library") }
        }
    }
}

/** How to save the first article, above the ones the account came with. */
@Composable
private fun SaveIntro(importUrl: String, onDismiss: () -> Unit) {
    val context = LocalContext.current
    Surface(
        color = MaterialTheme.colorScheme.surfaceVariant,
        shape = MaterialTheme.shapes.large,
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp).testTag("save-intro"),
    ) {
        Row(Modifier.padding(start = 16.dp, top = 4.dp, end = 4.dp, bottom = 12.dp), verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f).padding(top = 12.dp)) {
                Text("Save your first article", style = MaterialTheme.typography.titleMedium)
                Text(
                    "Open a page in your browser, tap Share and choose Texthyper.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(top = 4.dp),
                )
                OutlinedButton(
                    onClick = { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(importUrl))) },
                    modifier = Modifier.padding(top = 12.dp).testTag("import-library"),
                ) { Text("Import your library") }
            }
            IconButton(onClick = onDismiss) {
                Icon(Icons.Outlined.Close, contentDescription = "Dismiss", modifier = Modifier.size(18.dp))
            }
        }
    }
}

/** Scrollable, so pull to refresh works on an empty list. */
@Composable
private fun Message(title: String, body: String, modifier: Modifier = Modifier, action: @Composable () -> Unit = {}) {
    LazyColumn(modifier.fillMaxSize()) {
        item {
            Column(Modifier.fillMaxWidth().padding(horizontal = 40.dp, vertical = 96.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(title, style = MaterialTheme.typography.titleLarge, textAlign = TextAlign.Center)
                if (body.isNotEmpty()) {
                    Text(
                        body,
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.padding(top = 8.dp),
                    )
                }
                action()
            }
        }
    }
}
