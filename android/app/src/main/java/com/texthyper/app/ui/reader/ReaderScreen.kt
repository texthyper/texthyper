package com.texthyper.app.ui.reader

import android.app.Activity
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.Notes
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.outlined.Archive
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.FavoriteBorder
import androidx.compose.material.icons.outlined.Flag
import androidx.compose.material.icons.outlined.MoreVert
import androidx.compose.material.icons.outlined.OpenInBrowser
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material.icons.outlined.TextFields
import androidx.compose.material.icons.outlined.Unarchive
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.core.view.WindowCompat
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.texthyper.app.AppContainer
import com.texthyper.app.api.ArticlePatch
import com.texthyper.app.data.isLocalId
import com.texthyper.app.ui.library.EditTitlePrompt
import com.texthyper.app.ui.library.ReportSheet
import com.texthyper.app.ui.theme.ArticleTitleStyle
import com.texthyper.app.ui.theme.BrandColors
import com.texthyper.app.ui.theme.TexthyperTheme
import kotlinx.coroutines.launch

/** Page colours per reading theme, so the bars match the page. */
data class ReaderChrome(val background: Color, val content: Color, val dark: Boolean)

fun chromeFor(theme: String) = when (theme) {
    "sepia" -> ReaderChrome(Color(0xFFF8F1E3), Color(0xFF3B3026), dark = false)
    "dark" -> ReaderChrome(Color(0xFF161616), Color(0xFFF0F0F0), dark = true)
    "black" -> ReaderChrome(Color(0xFF000000), Color(0xFFE6E6E6), dark = true)
    else -> ReaderChrome(Color(0xFFFFFFFF), Color(0xFF111111), dark = false)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ReaderScreen(
    container: AppContainer,
    articleId: String,
    scrollToHighlight: String?,
    onBack: (() -> Unit)?,
    onDeleted: () -> Unit,
    onArchived: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val systemDark = isSystemInDarkTheme()
    val currentSystemDark by rememberUpdatedState(systemDark)
    val dao = container.db.library()
    val article by dao.observeArticle(articleId).collectAsStateWithLifecycle(initialValue = null)
    val highlights by dao.observeHighlights(articleId).collectAsStateWithLifecycle(initialValue = emptyList())
    val settings by container.readerSettings.settings.collectAsStateWithLifecycle()

    val controller = remember(articleId) {
        ReaderController(context, container, articleId, scope, { currentSystemDark }, scrollToHighlight)
    }
    DisposableEffect(controller) { onDispose { controller.destroy() } }
    controller.onOpenLink = { uri -> context.startActivity(Intent(Intent.ACTION_VIEW, uri)) }

    val load by controller.load.collectAsStateWithLifecycle()
    val orphaned by controller.orphaned.collectAsStateWithLifecycle()
    val tapped by controller.tappedHighlight.collectAsStateWithLifecycle()
    val fraction by controller.fraction.collectAsStateWithLifecycle()

    val opened = remember(articleId) { mutableStateOf(false) }
    LaunchedEffect(article?.id) {
        val current = article ?: return@LaunchedEffect
        if (!opened.value) {
            opened.value = true
            controller.open(current)
        }
    }
    LaunchedEffect(article?.title) { article?.let { controller.titleChanged(it.title) } }
    LaunchedEffect(highlights) { controller.highlightsChanged(highlights) }
    LaunchedEffect(settings, systemDark) { controller.applySettings(settings) }

    var showTextSettings by remember { mutableStateOf(false) }
    var showHighlights by remember { mutableStateOf(false) }
    var menuOpen by remember { mutableStateOf(false) }
    var editingTitle by remember { mutableStateOf(false) }
    var reporting by remember { mutableStateOf(false) }

    val chrome = chromeFor(settings.resolvedTheme(systemDark))
    val view = LocalView.current
    DisposableEffect(chrome.dark) {
        val window = (view.context as? Activity)?.window
        val bars = window?.let { WindowCompat.getInsetsController(it, view) }
        val wasLight = bars?.isAppearanceLightStatusBars
        bars?.isAppearanceLightStatusBars = !chrome.dark
        onDispose { if (wasLight != null) bars.isAppearanceLightStatusBars = wasLight }
    }

    TexthyperTheme(dark = chrome.dark) {
        Scaffold(
            containerColor = chrome.background,
            topBar = {
                Column {
                    TopAppBar(
                        title = {},
                        colors = TopAppBarDefaults.topAppBarColors(
                            containerColor = chrome.background,
                            navigationIconContentColor = chrome.content,
                            actionIconContentColor = chrome.content,
                        ),
                        navigationIcon = {
                            if (onBack != null) {
                                IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back") }
                            }
                        },
                        actions = {
                            val current = article
                            IconButton(onClick = { showTextSettings = true }) { Icon(Icons.Outlined.TextFields, contentDescription = "Text settings") }
                            IconButton(onClick = { showHighlights = true }) {
                                BadgedBox(badge = { if (highlights.isNotEmpty()) Badge(containerColor = BrandColors.yellow, contentColor = BrandColors.onYellow) { Text("${highlights.size}") } }) {
                                    Icon(Icons.AutoMirrored.Outlined.Notes, contentDescription = "Highlights")
                                }
                            }
                            if (current != null) {
                                IconButton(onClick = {
                                    scope.launch {
                                        container.changes.patch(current.id, ArticlePatch(liked = !current.liked))
                                        container.requestSync()
                                    }
                                }) {
                                    if (current.liked) {
                                        Icon(Icons.Filled.Favorite, contentDescription = "Unlike", tint = BrandColors.like)
                                    } else {
                                        Icon(Icons.Outlined.FavoriteBorder, contentDescription = "Like")
                                    }
                                }
                                IconButton(onClick = {
                                    // On the app's scope: archiving closes the reader, and its own scope with it.
                                    container.scope.launch {
                                        container.changes.patch(current.id, ArticlePatch(archived = !current.archived))
                                        container.requestSync()
                                    }
                                    if (!current.archived) onArchived()
                                }) {
                                    Icon(
                                        if (current.archived) Icons.Outlined.Unarchive else Icons.Outlined.Archive,
                                        contentDescription = if (current.archived) "Move to Home" else "Archive",
                                    )
                                }
                                Box {
                                    IconButton(onClick = { menuOpen = true }) { Icon(Icons.Outlined.MoreVert, contentDescription = "More") }
                                    DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                                        DropdownMenuItem(
                                            text = { Text("Open original") },
                                            leadingIcon = { Icon(Icons.Outlined.OpenInBrowser, null) },
                                            onClick = {
                                                menuOpen = false
                                                context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(current.url)))
                                            },
                                        )
                                        DropdownMenuItem(
                                            text = { Text("Share link") },
                                            leadingIcon = { Icon(Icons.Outlined.Share, null) },
                                            onClick = {
                                                menuOpen = false
                                                val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                                                    .putExtra(Intent.EXTRA_TEXT, current.url)
                                                    .putExtra(Intent.EXTRA_SUBJECT, current.title)
                                                context.startActivity(Intent.createChooser(send, null))
                                            },
                                        )
                                        if (!isLocalId(current.id)) {
                                            DropdownMenuItem(
                                                text = { Text("Edit title…") },
                                                leadingIcon = { Icon(Icons.Outlined.Edit, null) },
                                                onClick = {
                                                    menuOpen = false
                                                    editingTitle = true
                                                },
                                            )
                                            DropdownMenuItem(
                                                text = { Text("Report a problem") },
                                                leadingIcon = { Icon(Icons.Outlined.Flag, null) },
                                                onClick = {
                                                    menuOpen = false
                                                    reporting = true
                                                },
                                            )
                                        }
                                        DropdownMenuItem(
                                            text = { Text("Delete") },
                                            leadingIcon = { Icon(Icons.Outlined.Delete, null) },
                                            onClick = {
                                                menuOpen = false
                                                scope.launch {
                                                    container.changes.delete(current.id)
                                                    container.requestSync()
                                                    onDeleted()
                                                }
                                            },
                                        )
                                    }
                                }
                            }
                        },
                    )
                    LinearProgressIndicator(
                        progress = { fraction.toFloat() },
                        modifier = Modifier.fillMaxWidth().height(2.dp),
                        color = MaterialTheme.colorScheme.primary,
                        trackColor = Color.Transparent,
                        drawStopIndicator = {},
                    )
                }
            },
        ) { padding ->
            Box(Modifier.fillMaxSize().padding(padding).background(chrome.background)) {
                AndroidView(factory = { controller.webView }, modifier = Modifier.fillMaxSize())
                when (val state = load) {
                    ReaderLoad.Loading -> Box(Modifier.fillMaxSize().background(chrome.background), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator()
                    }
                    is ReaderLoad.Unavailable -> Box(Modifier.fillMaxSize().background(chrome.background).padding(32.dp), contentAlignment = Alignment.Center) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text(article?.title.orEmpty(), style = ArticleTitleStyle, color = chrome.content, textAlign = TextAlign.Center)
                            Text(
                                state.message,
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                textAlign = TextAlign.Center,
                                modifier = Modifier.padding(top = 12.dp),
                            )
                        }
                    }
                    ReaderLoad.Ready -> Unit
                }
            }
        }

        if (showTextSettings) {
            TextSettingsSheet(settings, onChange = { change -> container.readerSettings.update(change) }, onDismiss = { showTextSettings = false })
        }
        if (showHighlights) {
            HighlightsSheet(
                highlights = highlights,
                orphaned = orphaned,
                articleTitle = article?.title.orEmpty(),
                articleUrl = article?.url.orEmpty(),
                onSelect = { id ->
                    showHighlights = false
                    controller.showHighlight(id)
                },
                onDismiss = { showHighlights = false },
            )
        }
        if (editingTitle) {
            EditTitlePrompt(
                current = article?.title.orEmpty(),
                onSave = { title ->
                    scope.launch {
                        container.changes.patch(articleId, ArticlePatch(title = title))
                        container.requestSync()
                    }
                },
                onDismiss = { editingTitle = false },
            )
        }
        if (reporting) {
            ReportSheet(container.api, articleId, onDismiss = { reporting = false })
        }
        tapped?.let { request ->
            val highlight = request.resolve(highlights)
            if (highlight != null) key(request.start, request.end) {
                HighlightSheet(
                    highlight = highlight,
                    article = article,
                    startEditingNote = request.editNote,
                    onColor = { controller.updateHighlight(highlight.id, color = it) },
                    onNote = { controller.updateHighlight(highlight.id, comment = it) },
                    onDelete = { controller.deleteHighlight(highlight.id) },
                    onDismiss = { controller.dismissHighlight() },
                )
            }
        }
    }
}
