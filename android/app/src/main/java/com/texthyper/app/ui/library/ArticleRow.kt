package com.texthyper.app.ui.library

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.outlined.CloudOff
import androidx.compose.material.icons.outlined.RadioButtonUnchecked
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import com.texthyper.app.data.Article
import com.texthyper.app.data.ArticleStorage
import com.texthyper.app.ui.theme.ArticleTitleStyle
import com.texthyper.app.ui.theme.BrandColors

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ArticleRow(
    article: Article,
    storage: ArticleStorage,
    selecting: Boolean,
    selected: Boolean,
    active: Boolean,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    // The downloaded copy when there is one; looking it up reads a file, so not while composing.
    val thumbnail by produceState<Any?>(null, article.id, article.leadImageUrl, article.imagesDownloaded) {
        val url = article.leadImageUrl
        value = url?.let {
            withContext(Dispatchers.IO) { storage.imageManifest(article.id)[url]?.let { storage.imageFile(article.id, it) } } ?: url
        }
    }
    Row(
        modifier
            .fillMaxWidth()
            .background(
                when {
                    selected || active -> MaterialTheme.colorScheme.primaryContainer
                    else -> MaterialTheme.colorScheme.surface
                },
            )
            .combinedClickable(onClick = onClick, onLongClick = onLongClick)
            .padding(horizontal = 20.dp, vertical = 14.dp),
        verticalAlignment = Alignment.Top,
    ) {
        if (selecting) {
            Icon(
                if (selected) Icons.Filled.CheckCircle else Icons.Outlined.RadioButtonUnchecked,
                contentDescription = if (selected) "Selected" else "Not selected",
                tint = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline,
                modifier = Modifier.padding(end = 14.dp, top = 2.dp),
            )
        }
        Column(Modifier.weight(1f)) {
            Text(source(article), style = MetaStyle, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(article.title, style = ArticleTitleStyle, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 4.dp))
            article.excerpt?.takeIf { it.isNotBlank() }?.let {
                Text(
                    it,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 4.dp),
                )
            }
            Footer(article)
        }
        if (article.leadImageUrl != null) {
            Spacer(Modifier.width(14.dp))
            AsyncImage(
                model = thumbnail,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.size(72.dp).clip(RoundedCornerShape(12.dp)).background(MaterialTheme.colorScheme.surfaceVariant),
            )
        }
    }
}

private val MetaStyle: TextStyle
    @Composable get() = MaterialTheme.typography.labelLarge.copy(fontSize = 13.sp)

private fun source(article: Article): String =
    listOfNotNull(article.domain, article.author?.takeIf { it.isNotBlank() && !it.equals(article.domain, ignoreCase = true) }).joinToString(" · ")

private val Article.isInProgress get() = progressFraction > 0.02 && progressFraction < 0.98

private fun length(article: Article): String? = when {
    article.isPending -> "Saving…"
    article.isFailed -> article.failureReason ?: "Couldn't save"
    else -> article.readingMinutes?.let { if (article.isInProgress) "${article.minutesLeft} of $it min left" else "$it min" }
}

/** What is left to read, and what was marked. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Footer(article: Article) {
    val length = length(article)
    val notDownloaded = article.isReady && !article.hasContent
    if (length == null && !notDownloaded && !article.liked && article.highlightCount == 0) return
    FlowRow(
        Modifier.padding(top = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
        itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        if (article.liked) {
            Icon(Icons.Filled.Favorite, contentDescription = "Liked", tint = BrandColors.like, modifier = Modifier.size(14.dp))
        }
        if (length != null) {
            Text(
                length,
                style = MetaStyle,
                color = if (article.isFailed) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
            )
        }
        if (notDownloaded) {
            Icon(Icons.Outlined.CloudOff, contentDescription = "Not downloaded", tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(14.dp))
        }
        if (article.isInProgress) ReadProgress(article.progressFraction.toFloat())
        if (article.highlightCount > 0) {
            Text(
                if (article.highlightCount == 1) "1 highlight" else "${article.highlightCount} highlights",
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onTertiaryContainer,
                maxLines = 1,
                modifier = Modifier
                    .background(MaterialTheme.colorScheme.tertiaryContainer, RoundedCornerShape(6.dp))
                    .padding(horizontal = 8.dp, vertical = 2.dp),
            )
        }
    }
}

@Composable
private fun ReadProgress(fraction: Float) {
    Box(Modifier.size(44.dp, 5.dp).clip(CircleShape).background(MaterialTheme.colorScheme.outlineVariant)) {
        Box(Modifier.fillMaxHeight().fillMaxWidth(fraction).background(MaterialTheme.colorScheme.onSurface))
    }
}
