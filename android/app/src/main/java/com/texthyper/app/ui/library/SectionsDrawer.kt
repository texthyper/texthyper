package com.texthyper.app.ui.library

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Archive
import androidx.compose.material.icons.outlined.EditNote
import androidx.compose.material.icons.outlined.FavoriteBorder
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.outlined.Sell
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationDrawerItem
import androidx.compose.material3.NavigationDrawerItemDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.texthyper.app.AppContainer
import com.texthyper.app.ui.theme.WordMark
import com.texthyper.app.ui.settings.syncStatusText

@Composable
fun SectionsDrawer(
    container: AppContainer,
    selected: Section,
    onSelect: (Section) -> Unit,
    onSettings: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val dao = container.db.library()
    val counts by container.counts.collectAsStateWithLifecycle()
    val folders by dao.observeFolders().collectAsStateWithLifecycle(initialValue = emptyList())
    val tags by dao.observeTags().collectAsStateWithLifecycle(initialValue = emptyList())
    val syncState by dao.observeSyncState().collectAsStateWithLifecycle(initialValue = null)
    val pending by dao.observePendingCount().collectAsStateWithLifecycle(initialValue = 0)

    Column(modifier.fillMaxHeight()) {
        WordMark(Modifier.padding(start = 28.dp, top = 24.dp, bottom = 20.dp))
        LazyColumn(Modifier.weight(1f).padding(horizontal = 12.dp)) {
            item { Entry(Section.Home, Icons.Outlined.Home, counts.home, selected, onSelect) }
            item { Entry(Section.Liked, Icons.Outlined.FavoriteBorder, counts.liked, selected, onSelect) }
            item { Entry(Section.Archive, Icons.Outlined.Archive, counts.archive, selected, onSelect) }
            item { Entry(Section.Notes, Icons.Outlined.EditNote, counts.notes, selected, onSelect) }
            if (folders.isNotEmpty()) {
                item { Header("Folders") }
                items(folders, key = { "folder:${it.id}" }) { folder ->
                    val section = Section.InFolder(folder.id, folder.name)
                    Entry(section, Icons.Outlined.Folder, counts.folders[folder.id], selected, onSelect)
                }
            }
            if (tags.isNotEmpty()) {
                item { Header("Tags") }
                items(tags, key = { "tag:${it.key}" }) { tag ->
                    val section = Section.Tagged(tag.name)
                    Entry(section, Icons.Outlined.Sell, counts.tags[tag.key], selected, onSelect, label = tag.name)
                }
            }
        }
        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
        NavigationDrawerItem(
            label = {
                Column {
                    Text("Settings")
                    Text(
                        syncStatusText(syncState, pending),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            },
            icon = { Icon(Icons.Outlined.Settings, contentDescription = null) },
            selected = false,
            onClick = onSettings,
            modifier = Modifier.padding(12.dp),
        )
    }
}

@Composable
private fun Entry(
    section: Section,
    icon: ImageVector,
    count: Int?,
    selected: Section,
    onSelect: (Section) -> Unit,
    label: String = section.title,
) {
    NavigationDrawerItem(
        label = { Text(label) },
        icon = { Icon(icon, contentDescription = null) },
        badge = { if (count != null && count > 0) Text(count.toString(), style = MaterialTheme.typography.labelMedium) },
        selected = selected.key == section.key,
        onClick = { onSelect(section) },
        colors = NavigationDrawerItemDefaults.colors(
            selectedContainerColor = MaterialTheme.colorScheme.primaryContainer,
            selectedTextColor = MaterialTheme.colorScheme.onPrimaryContainer,
            selectedIconColor = MaterialTheme.colorScheme.onPrimaryContainer,
        ),
    )
}

@Composable
private fun Header(title: String) {
    Text(
        title,
        style = MaterialTheme.typography.labelMedium,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(start = 16.dp, top = 20.dp, bottom = 6.dp),
    )
}
