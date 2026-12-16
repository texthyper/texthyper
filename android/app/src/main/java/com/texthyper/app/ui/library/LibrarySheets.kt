package com.texthyper.app.ui.library

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CreateNewFolder
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItem
import androidx.compose.ui.graphics.Color
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import com.texthyper.app.data.Folder
import com.texthyper.app.data.Tag

/** Where to move articles: Home, a folder, or a new folder (needs the network). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MoveSheet(
    folders: List<Folder>,
    currentFolderId: String?,
    onMove: (folderId: String?) -> Unit,
    onCreateFolder: (name: String) -> Unit,
    onDismiss: () -> Unit,
) {
    var naming by remember { mutableStateOf(false) }
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Text("Move to", style = MaterialTheme.typography.titleLarge, modifier = Modifier.padding(horizontal = 24.dp, vertical = 8.dp))
        LazyColumn(Modifier.padding(bottom = 24.dp)) {
            item {
                ListItem(
                    colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                    headlineContent = { Text("Home") },
                    leadingContent = { Icon(Icons.Outlined.Home, null) },
                    trailingContent = { if (currentFolderId == null) Text("Current", style = MaterialTheme.typography.labelSmall) },
                    modifier = Modifier.clickable { onMove(null) },
                )
            }
            items(folders, key = { it.id }) { folder ->
                ListItem(
                    colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                    headlineContent = { Text(folder.name) },
                    leadingContent = { Icon(Icons.Outlined.Folder, null) },
                    trailingContent = { if (currentFolderId == folder.id) Text("Current", style = MaterialTheme.typography.labelSmall) },
                    modifier = Modifier.clickable { onMove(folder.id) },
                )
            }
            item {
                ListItem(
                    colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                    headlineContent = { Text("New folder…") },
                    leadingContent = { Icon(Icons.Outlined.CreateNewFolder, null) },
                    modifier = Modifier.clickable { naming = true },
                )
            }
        }
    }
    if (naming) {
        TextPrompt(
            title = "New folder",
            label = "Name",
            confirm = "Create",
            onConfirm = {
                naming = false
                onCreateFolder(it)
            },
            onDismiss = { naming = false },
        )
    }
}

/** Tags for one or more articles; checked tags apply to all of them. Dismissing saves, including a tag still in the field. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TagsSheet(
    allTags: List<Tag>,
    initiallyChecked: Set<String>,
    onDone: (Set<String>) -> Unit,
) {
    var checked by remember { mutableStateOf(initiallyChecked.map { it.lowercase() }.toSet()) }
    var extra by remember { mutableStateOf(listOf<String>()) }
    var newTag by remember { mutableStateOf("") }
    val names = (allTags.map { it.name } + extra).distinctBy { it.lowercase() }.sortedBy { it.lowercase() }

    fun addTag() {
        val name = newTag.trim()
        if (name.isEmpty()) return
        if (names.none { it.equals(name, ignoreCase = true) }) extra = extra + name
        checked = checked + name.lowercase()
        newTag = ""
    }

    fun finish() {
        addTag()
        onDone((names + extra).distinctBy { it.lowercase() }.filter { it.lowercase() in checked }.toSet())
    }

    ModalBottomSheet(onDismissRequest = ::finish) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 24.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("Tags", style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
            TextButton(onClick = ::finish) { Text("Done") }
        }
        OutlinedTextField(
            value = newTag,
            onValueChange = { newTag = it.removePrefix("#") },
            placeholder = { Text("New tag") },
            singleLine = true,
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = { addTag() }),
            modifier = Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 8.dp),
        )
        LazyColumn(Modifier.padding(bottom = 24.dp)) {
            items(names, key = { it.lowercase() }) { name ->
                val isChecked = name.lowercase() in checked
                ListItem(
                    colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                    headlineContent = { Text(name) },
                    leadingContent = {
                        Checkbox(checked = isChecked, onCheckedChange = { checked = if (it) checked + name.lowercase() else checked - name.lowercase() })
                    },
                    modifier = Modifier.clickable { checked = if (isChecked) checked - name.lowercase() else checked + name.lowercase() },
                )
            }
        }
    }
}

/** The server refuses longer titles. */
private const val MAX_TITLE_LENGTH = 500

@Composable
fun EditTitlePrompt(current: String, onSave: (String) -> Unit, onDismiss: () -> Unit) {
    TextPrompt(
        title = "Edit title",
        label = "Title",
        confirm = "Save",
        initial = current,
        maxLines = 4,
        onConfirm = { text ->
            val title = text.replace(Regex("\\s+"), " ").take(MAX_TITLE_LENGTH).trim()
            if (title != current) onSave(title)
            onDismiss()
        },
        onDismiss = onDismiss,
    )
}

@Composable
fun TextPrompt(
    title: String,
    label: String,
    confirm: String,
    initial: String = "",
    keyboardType: KeyboardType = KeyboardType.Text,
    maxLines: Int = 1,
    onConfirm: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    var field by remember { mutableStateOf(TextFieldValue(initial, TextRange(initial.length))) }
    val text = field.text
    val focus = remember { FocusRequester() }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column {
                OutlinedTextField(
                    value = field,
                    onValueChange = { field = it },
                    label = { Text(label) },
                    singleLine = maxLines == 1,
                    maxLines = maxLines,
                    keyboardOptions = KeyboardOptions(keyboardType = keyboardType, imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { if (text.isNotBlank()) onConfirm(text.trim()) }),
                    modifier = Modifier.fillMaxWidth().focusRequester(focus).testTag("prompt-field"),
                )
            }
            LaunchedEffect(Unit) { focus.requestFocus() }
        },
        confirmButton = { TextButton(onClick = { onConfirm(text.trim()) }, enabled = text.isNotBlank()) { Text(confirm) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}
