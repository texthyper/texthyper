package com.texthyper.app.share

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.outlined.Archive
import androidx.compose.material.icons.outlined.DriveFileMove
import androidx.compose.material.icons.outlined.Sell
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.texthyper.app.AppContainer
import com.texthyper.app.MainActivity
import com.texthyper.app.TexthyperApplication
import com.texthyper.app.api.ArticlePatch
import com.texthyper.app.api.FolderChange
import com.texthyper.app.api.SaveArticleInput
import com.texthyper.app.data.Article
import com.texthyper.app.data.Folder
import com.texthyper.app.ui.library.MoveSheet
import com.texthyper.app.ui.library.TagsSheet
import com.texthyper.app.ui.theme.ArticleTitleStyle
import com.texthyper.app.ui.theme.TexthyperTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Receives links from other apps' share sheets and saves them, offline if need be. */
class ShareActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val container = (application as TexthyperApplication).container
        val shared = SharedLink.from(intent)
        setContent {
            TexthyperTheme {
                ShareSheet(
                    container = container,
                    shared = shared,
                    firstLaunch = savedInstanceState == null,
                    onOpenApp = {
                        startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        finish()
                    },
                    onClose = ::finish,
                )
            }
        }
    }
}

data class SharedLink(val url: String, val title: String?) {
    companion object {
        private val URL = Regex("""https?://[^\s<>"]+""")

        fun from(intent: Intent?): SharedLink? {
            if (intent?.action != Intent.ACTION_SEND) return null
            val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return null
            val url = URL.find(text)?.value?.trimEnd('.', ',', ')', ';') ?: return null
            val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)?.trim()?.takeIf { it.isNotEmpty() && it != url }
            return SharedLink(url, subject)
        }
    }
}

private sealed interface Sheet {
    data object Tags : Sheet
    data object Move : Sheet
}

@Composable
private fun ShareSheet(
    container: AppContainer,
    shared: SharedLink?,
    firstLaunch: Boolean,
    onOpenApp: () -> Unit,
    onClose: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    val dao = container.db.library()
    val signedIn = container.session.token != null
    var saved by remember { mutableStateOf<Article?>(null) }
    var visible by remember { mutableStateOf(false) }
    var touched by remember { mutableStateOf(false) }
    var sheet by remember { mutableStateOf<Sheet?>(null) }
    val folders by dao.observeFolders().collectAsStateWithLifecycle(initialValue = emptyList())
    val tags by dao.observeTags().collectAsStateWithLifecycle(initialValue = emptyList())
    val live by remember(shared?.url) { dao.observeArticleByUrl(shared?.url.orEmpty()) }.collectAsStateWithLifecycle(initialValue = null)
    val current = live ?: saved

    fun close() {
        scope.launch {
            visible = false
            delay(200)
            onClose()
        }
    }

    // The outbox can swap a local id for the server's while the card is up; edit by URL.
    fun patch(change: ArticlePatch) {
        touched = true
        val url = shared?.url ?: return
        container.scope.launch {
            val article = dao.articleByUrl(url) ?: return@launch
            container.changes.patch(article.id, change)
            container.requestSync(delayMillis = 0)
        }
    }

    LaunchedEffect(Unit) {
        visible = true
        if (signedIn && shared != null) {
            saved = if (firstLaunch) {
                container.changes.save(SaveArticleInput(url = shared.url, title = shared.title)).also {
                    container.requestSync(delayMillis = 0)
                }
            } else {
                dao.articleByUrl(shared.url)
            }
        }
    }

    LaunchedEffect(saved, touched, sheet) {
        val seconds = container.preferences.shareDismissSeconds
        if (saved != null && !touched && sheet == null && seconds > 0) {
            delay(seconds * 1000L)
            close()
        }
    }

    Box(
        Modifier
            .fillMaxSize()
            .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { close() },
        contentAlignment = Alignment.BottomCenter,
    ) {
        AnimatedVisibility(visible, enter = slideInVertically { it }, exit = slideOutVertically { it }) {
            Card(
                shape = RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp),
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLow),
                modifier = Modifier
                    .widthIn(max = 560.dp)
                    .fillMaxWidth()
                    .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { touched = true }
                    .testTag("share-card"),
            ) {
                Column(Modifier.navigationBarsPadding().padding(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    when {
                        !signedIn -> {
                            Text("Log in to save links", style = MaterialTheme.typography.titleLarge)
                            Text(
                                "Open Texthyper and log in, then share the link again.",
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Button(onClick = onOpenApp) { Text("Open Texthyper") }
                                TextButton(onClick = ::close) { Text("Cancel") }
                            }
                        }
                        shared == null -> {
                            Text("No link to save", style = MaterialTheme.typography.titleLarge)
                            Text(
                                "Texthyper saves web pages. Share a link from your browser or another app.",
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                            TextButton(onClick = ::close) { Text("Close") }
                        }
                        else -> SavedCard(
                            article = current,
                            url = shared.url,
                            folderName = folders.firstOrNull { it.id == current?.folderId }?.name,
                            onTags = { touched = true; sheet = Sheet.Tags },
                            onMove = { touched = true; sheet = Sheet.Move },
                            onArchive = {
                                patch(ArticlePatch(archived = current?.archived != true))
                            },
                            onDone = ::close,
                        )
                    }
                }
            }
        }
    }

    when (sheet) {
        Sheet.Tags -> TagsSheet(
            allTags = tags,
            initiallyChecked = current?.tags.orEmpty().toSet(),
            onDone = { names ->
                sheet = null
                if (names.map(String::lowercase).toSet() != current?.tags.orEmpty().map(String::lowercase).toSet()) {
                    patch(ArticlePatch(tags = names.toList()))
                }
            },
        )
        Sheet.Move -> MoveSheet(
            folders = folders,
            currentFolderId = current?.folderId,
            onMove = { folderId ->
                sheet = null
                patch(ArticlePatch(folder = folderId?.let { FolderChange.MoveTo(it) } ?: FolderChange.Clear))
            },
            onCreateFolder = { name ->
                sheet = null
                container.scope.launch {
                    runCatching { container.api.createFolder(name) }.getOrNull()?.let { folder ->
                        dao.upsert(Folder(folder.id, folder.name, folder.position ?: 0))
                        patch(ArticlePatch(folder = FolderChange.MoveTo(folder.id)))
                    }
                }
            },
            onDismiss = { sheet = null },
        )
        null -> Unit
    }
}

@Composable
private fun SavedCard(
    article: Article?,
    url: String,
    folderName: String?,
    onTags: () -> Unit,
    onMove: () -> Unit,
    onArchive: () -> Unit,
    onDone: () -> Unit,
) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(22.dp))
        Text(
            when {
                article?.archived == true -> "Saved to Archive"
                folderName != null -> "Saved to $folderName"
                else -> "Saved to Texthyper"
            },
            style = MaterialTheme.typography.titleMedium,
            modifier = Modifier.weight(1f),
        )
        TextButton(onClick = onDone) { Text("Done") }
    }
    Text(
        article?.title ?: url,
        style = ArticleTitleStyle,
        maxLines = 2,
        overflow = TextOverflow.Ellipsis,
    )
    if (article?.tags?.isNotEmpty() == true) {
        Text(
            article.tags.joinToString("  ") { "#$it" },
            style = MaterialTheme.typography.labelMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        OutlinedButton(onClick = onTags, enabled = article != null) {
            Icon(Icons.Outlined.Sell, contentDescription = null, modifier = Modifier.size(18.dp))
            Text("Tag", modifier = Modifier.padding(start = 6.dp))
        }
        OutlinedButton(onClick = onMove, enabled = article != null) {
            Icon(Icons.Outlined.DriveFileMove, contentDescription = null, modifier = Modifier.size(18.dp))
            Text("Move", modifier = Modifier.padding(start = 6.dp))
        }
        OutlinedButton(onClick = onArchive, enabled = article != null) {
            Icon(Icons.Outlined.Archive, contentDescription = null, modifier = Modifier.size(18.dp))
            Text(if (article?.archived == true) "Unarchive" else "Archive", modifier = Modifier.padding(start = 6.dp))
        }
    }
}
