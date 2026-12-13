package com.texthyper.app.ui.reader

import android.content.Intent
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Remove
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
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
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.texthyper.app.data.Article
import com.texthyper.app.data.Highlight
import com.texthyper.app.ui.theme.Fonts
import com.texthyper.app.ui.theme.HighlightColors
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HighlightSheet(
    highlight: Highlight,
    article: Article?,
    startEditingNote: Boolean,
    onColor: (String) -> Unit,
    onNote: (String) -> Unit,
    onDelete: () -> Unit,
    onDismiss: () -> Unit,
) {
    var note by remember { mutableStateOf(highlight.comment.orEmpty()) }
    var editing by remember { mutableStateOf(startEditingNote) }
    val focus = remember { FocusRequester() }
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    ModalBottomSheet(
        onDismissRequest = {
            if (editing && note != highlight.comment.orEmpty()) onNote(note)
            onDismiss()
        },
        sheetState = sheetState,
    ) {
        Column(Modifier.padding(horizontal = 24.dp).padding(bottom = 24.dp)) {
            Row(Modifier.fillMaxWidth()) {
                Box(Modifier.width(3.dp).height(48.dp).background(HighlightColors.swatch(highlight.color), RoundedCornerShape(2.dp)))
                Text(
                    highlight.quoteExact,
                    style = MaterialTheme.typography.bodyLarge.copy(fontFamily = Fonts.serif),
                    maxLines = 6,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(start = 12.dp),
                )
            }
            Spacer(Modifier.height(20.dp))
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                HighlightColors.all.forEach { color ->
                    val selected = color == highlight.color
                    Box(
                        Modifier
                            .size(32.dp)
                            .background(HighlightColors.swatch(color), CircleShape)
                            .border(BorderStroke(if (selected) 2.dp else 0.dp, MaterialTheme.colorScheme.onSurface), CircleShape)
                            .clickable { onColor(color) }
                            .testTag("color-$color"),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (selected) Icon(Icons.Filled.Check, contentDescription = color, modifier = Modifier.size(18.dp), tint = Color(0xFF1A1A1A))
                    }
                }
                Spacer(Modifier.weight(1f))
                if (article != null) {
                    val context = LocalContext.current
                    val scope = rememberCoroutineScope()
                    IconButton(onClick = { scope.launch { HighlightCard.share(context, highlight, article) } }, modifier = Modifier.testTag("share-highlight")) {
                        Icon(Icons.Outlined.Share, contentDescription = "Share highlight")
                    }
                }
                IconButton(onClick = onDelete) { Icon(Icons.Outlined.Delete, contentDescription = "Delete highlight") }
            }
            Spacer(Modifier.height(16.dp))
            if (editing) {
                OutlinedTextField(
                    value = note,
                    onValueChange = { note = it },
                    placeholder = { Text("Add a note") },
                    minLines = 3,
                    modifier = Modifier.fillMaxWidth().focusRequester(focus).testTag("note-field"),
                )
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    TextButton(onClick = {
                        onNote(note)
                        editing = false
                    }) { Text("Save note") }
                }
                LaunchedEffect(Unit) { focus.requestFocus() }
            } else if (highlight.comment.isNullOrBlank()) {
                TextButton(onClick = { editing = true }) { Text("Add a note") }
            } else {
                Text(
                    highlight.comment,
                    style = MaterialTheme.typography.bodyMedium,
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(MaterialTheme.colorScheme.tertiaryContainer, RoundedCornerShape(8.dp))
                        .clickable { editing = true }
                        .padding(12.dp),
                    color = MaterialTheme.colorScheme.onTertiaryContainer,
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HighlightsSheet(
    highlights: List<Highlight>,
    orphaned: Set<String>,
    articleTitle: String,
    articleUrl: String,
    onSelect: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 24.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("Highlights", style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
            if (highlights.isNotEmpty()) {
                IconButton(onClick = {
                    val text = buildString {
                        appendLine(articleTitle)
                        appendLine(articleUrl)
                        highlights.forEach {
                            appendLine()
                            appendLine("> ${it.quoteExact}")
                            it.comment?.takeIf(String::isNotBlank)?.let { note -> appendLine(note) }
                        }
                    }
                    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text).putExtra(Intent.EXTRA_SUBJECT, articleTitle)
                    context.startActivity(Intent.createChooser(send, null))
                }) { Icon(Icons.Outlined.Share, contentDescription = "Share highlights") }
            }
        }
        if (highlights.isEmpty()) {
            Text(
                "Select text and choose Highlight or Note.",
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(24.dp),
            )
        }
        LazyColumn(Modifier.padding(bottom = 24.dp)) {
            items(highlights, key = { it.id }) { highlight ->
                val lost = highlight.id in orphaned
                Column(
                    Modifier
                        .fillMaxWidth()
                        .clickable(enabled = !lost) { onSelect(highlight.id) }
                        .padding(horizontal = 24.dp, vertical = 12.dp),
                ) {
                    Row {
                        Box(Modifier.width(3.dp).height(40.dp).background(HighlightColors.swatch(highlight.color), RoundedCornerShape(2.dp)))
                        Column(Modifier.padding(start = 12.dp)) {
                            Text(highlight.quoteExact, style = MaterialTheme.typography.bodyLarge.copy(fontFamily = Fonts.serif), maxLines = 4, overflow = TextOverflow.Ellipsis)
                            highlight.comment?.takeIf(String::isNotBlank)?.let {
                                Text(it, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 4.dp))
                            }
                            if (lost) {
                                Text(
                                    "Couldn't find this passage in the current text",
                                    style = MaterialTheme.typography.labelSmall,
                                    color = MaterialTheme.colorScheme.error,
                                    modifier = Modifier.padding(top = 4.dp),
                                )
                            }
                        }
                    }
                }
                HorizontalDivider(Modifier.padding(horizontal = 24.dp), color = MaterialTheme.colorScheme.outlineVariant)
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TextSettingsSheet(settings: ReaderSettings, onChange: ((ReaderSettings) -> ReaderSettings) -> Unit, onDismiss: () -> Unit) {
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(Modifier.padding(horizontal = 24.dp).padding(bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                ReaderTheme.entries.forEach { theme ->
                    val chrome = when (theme) {
                        ReaderTheme.System -> null
                        else -> chromeFor(theme.name.lowercase())
                    }
                    val selected = settings.theme == theme
                    Box(
                        Modifier
                            .weight(1f)
                            .height(44.dp)
                            .background(chrome?.background ?: MaterialTheme.colorScheme.surfaceVariant, RoundedCornerShape(10.dp))
                            .border(
                                BorderStroke(if (selected) 2.dp else 1.dp, if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline),
                                RoundedCornerShape(10.dp),
                            )
                            .clickable { onChange { it.copy(theme = theme) } },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(theme.label, style = MaterialTheme.typography.labelMedium, color = chrome?.content ?: MaterialTheme.colorScheme.onSurface)
                    }
                }
            }

            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ReaderFont.entries.forEach { font ->
                    FilterChip(
                        selected = settings.font == font,
                        onClick = { onChange { it.copy(font = font) } },
                        label = {
                            Text(
                                font.label,
                                fontFamily = when (font) {
                                    ReaderFont.Literata -> Fonts.serif
                                    ReaderFont.Serif -> FontFamily.Serif
                                    ReaderFont.Geist -> Fonts.sans
                                    ReaderFont.Roboto -> FontFamily.SansSerif
                                },
                            )
                        },
                    )
                }
            }

            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Size", style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
                IconButton(onClick = { onChange { it.copy(fontSize = (it.fontSize - 1).coerceIn(ReaderSettings.fontSizes)) } }) {
                    Icon(Icons.Outlined.Remove, contentDescription = "Smaller")
                }
                Text("${settings.fontSize}", style = MaterialTheme.typography.titleMedium, modifier = Modifier.width(32.dp))
                IconButton(onClick = { onChange { it.copy(fontSize = (it.fontSize + 1).coerceIn(ReaderSettings.fontSizes)) } }) {
                    Icon(Icons.Outlined.Add, contentDescription = "Larger")
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Line spacing", style = MaterialTheme.typography.bodyLarge)
                SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
                    ReaderSettings.lineHeights.forEachIndexed { index, value ->
                        SegmentedButton(
                            selected = settings.lineHeight == value,
                            onClick = { onChange { it.copy(lineHeight = value) } },
                            shape = SegmentedButtonDefaults.itemShape(index, ReaderSettings.lineHeights.size),
                            icon = {},
                        ) { Text("$value") }
                    }
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Width", style = MaterialTheme.typography.bodyLarge)
                val widths = listOf(1 to "Narrow", 2 to "Medium", 3 to "Wide")
                SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
                    widths.forEachIndexed { index, (value, label) ->
                        SegmentedButton(
                            selected = settings.width == value,
                            onClick = { onChange { it.copy(width = value) } },
                            shape = SegmentedButtonDefaults.itemShape(index, widths.size),
                            icon = {},
                        ) { Text(label) }
                    }
                }
            }

            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Justify", style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
                Switch(checked = settings.justify, onCheckedChange = { value -> onChange { it.copy(justify = value) } })
            }
        }
    }
}
