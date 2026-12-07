package com.texthyper.app.ui.notes

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.texthyper.app.AppContainer
import com.texthyper.app.ui.theme.BrandColors
import com.texthyper.app.ui.theme.Fonts

/** Every highlight that has a note, newest first, with the article it came from. */
@Composable
fun NotesList(container: AppContainer, onOpen: (articleId: String, highlightId: String?) -> Unit) {
    val dao = container.db.library()
    val notes by dao.observeNotes().collectAsStateWithLifecycle(initialValue = null)

    if (notes?.isEmpty() == true) {
        LazyColumn(Modifier.fillMaxSize()) {
            item {
                Column(Modifier.fillMaxWidth().padding(horizontal = 40.dp, vertical = 96.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("No notes yet", style = MaterialTheme.typography.titleLarge)
                    Text(
                        "Select text while reading and choose Note. Your notes collect here.",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.padding(top = 8.dp),
                    )
                }
            }
        }
        return
    }

    LazyColumn(Modifier.fillMaxSize().testTag("notes-list")) {
        items(notes.orEmpty(), key = { it.highlight.id }) { (note, articleTitle) ->
            Column(
                Modifier
                    .fillMaxWidth()
                    .clickable { onOpen(note.articleId, note.id) }
                    .padding(horizontal = 20.dp, vertical = 16.dp),
            ) {
                Text(note.comment.orEmpty(), style = MaterialTheme.typography.bodyLarge)
                // Marked as on the web's Notes page.
                val marker = SpanStyle(background = BrandColors.marker(note.color))
                Text(
                    buildAnnotatedString { withStyle(marker) { append(note.quoteExact) } },
                    style = MaterialTheme.typography.bodyLarge.copy(fontFamily = Fonts.serif),
                    maxLines = 4,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 10.dp),
                )
                Text(
                    articleTitle.orEmpty(),
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 10.dp),
                )
            }
            HorizontalDivider(Modifier.padding(start = 20.dp), color = MaterialTheme.colorScheme.outlineVariant)
        }
    }
}
