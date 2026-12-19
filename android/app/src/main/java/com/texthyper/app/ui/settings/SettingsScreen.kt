package com.texthyper.app.ui.settings

import android.content.Intent
import android.net.Uri
import android.text.format.DateUtils
import android.text.format.Formatter
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.texthyper.app.AppContainer
import com.texthyper.app.BuildConfig
import com.texthyper.app.api.ApiError
import com.texthyper.app.data.SyncProgress
import com.texthyper.app.data.SyncState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

fun syncStatusText(state: SyncState?, pending: Int): String {
    val waiting = if (pending == 1) "1 change waiting" else "$pending changes waiting"
    return when {
        state?.lastError != null && pending > 0 -> "${state.lastError} · $waiting"
        state?.lastError != null -> state.lastError
        pending > 0 -> waiting
        state?.lastSyncedAt != null && System.currentTimeMillis() - state.lastSyncedAt < DateUtils.MINUTE_IN_MILLIS -> "Synced just now"
        state?.lastSyncedAt != null -> "Synced " + DateUtils.getRelativeTimeSpanString(
            state.lastSyncedAt, System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS,
        )
        else -> "Not synced yet"
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(container: AppContainer, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val dao = container.db.library()
    val account by container.session.account.collectAsStateWithLifecycle()
    val syncState by dao.observeSyncState().collectAsStateWithLifecycle(initialValue = null)
    val pending by dao.observePendingCount().collectAsStateWithLifecycle(initialValue = 0)
    val progress by container.syncEngine.progress.collectAsStateWithLifecycle()
    val readerSettings by container.readerSettings.settings.collectAsStateWithLifecycle()
    var storageBytes by remember { mutableLongStateOf(-1L) }
    var shareDelay by remember { mutableStateOf(container.preferences.shareDismissSeconds) }
    var delayMenu by remember { mutableStateOf(false) }
    var confirmSignOut by remember { mutableStateOf(false) }
    var confirmDelete by remember { mutableStateOf(false) }

    LaunchedEffect(syncState) {
        storageBytes = withContext(Dispatchers.IO) { container.storage.totalSize() }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Settings") },
                navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, contentDescription = "Back") } },
            )
        },
    ) { padding ->
        Column(
            Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .wrapContentWidth(Alignment.CenterHorizontally)
                .widthIn(max = 640.dp),
        ) {
            Group("Account")
            ListItem(headlineContent = { Text(account?.email.orEmpty()) }, supportingContent = { Text(account?.serverUrl.orEmpty()) })
            if (account != null) {
                ListItem(
                    headlineContent = { Text("Delete account") },
                    supportingContent = { Text("Deletes your account and everything in it, on every device.") },
                    modifier = Modifier.clickable { confirmDelete = true },
                )
            }

            Group("Sync")
            ListItem(
                headlineContent = {
                    Text(
                        when (val p = progress) {
                            SyncProgress.Idle -> syncStatusText(syncState, pending)
                            SyncProgress.Pushing -> "Uploading changes…"
                            is SyncProgress.Pulling -> if (p.articles > 0) "Downloading changes (${p.articles})…" else "Downloading changes…"
                            SyncProgress.DownloadingContent -> "Saving articles for offline reading…"
                        },
                    )
                },
                trailingContent = {
                    TextButton(enabled = progress == SyncProgress.Idle, onClick = { scope.launch { container.syncNow() } }) { Text("Sync now") }
                },
            )
            ListItem(
                headlineContent = { Text("Offline storage") },
                supportingContent = { Text(if (storageBytes < 0) "…" else Formatter.formatShortFileSize(context, storageBytes)) },
            )

            account?.let { signedIn ->
                Group("Library")
                ListItem(
                    headlineContent = { Text("Import library") },
                    supportingContent = { Text("From Pocket, Instapaper, Readwise, and other apps. Opens Texthyper in your browser, where you sign in with the same email.") },
                    modifier = Modifier.clickable { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(signedIn.importUrl))) },
                )
            }

            Group("Reading")
            ListItem(
                headlineContent = { Text("Highlight when I lift my finger") },
                supportingContent = { Text("Selected text becomes a highlight right away, without the menu for copying or sharing it.") },
                trailingContent = {
                    Switch(
                        checked = readerSettings.highlightOnLift,
                        onCheckedChange = { on -> container.readerSettings.update { it.copy(highlightOnLift = on) } },
                    )
                },
                modifier = Modifier.clickable { container.readerSettings.update { it.copy(highlightOnLift = !it.highlightOnLift) } },
            )

            Group("Sharing")
            ListItem(
                headlineContent = { Text("Close the Saved card after") },
                trailingContent = {
                    TextButton(onClick = { delayMenu = true }) { Text(delayLabel(shareDelay)) }
                    DropdownMenu(expanded = delayMenu, onDismissRequest = { delayMenu = false }) {
                        listOf(2, 3, 5, 10, 0).forEach { seconds ->
                            DropdownMenuItem(text = { Text(delayLabel(seconds)) }, onClick = {
                                shareDelay = seconds
                                container.preferences.shareDismissSeconds = seconds
                                delayMenu = false
                            })
                        }
                    }
                },
                modifier = Modifier.clickable { delayMenu = true },
            )

            Group("About")
            listOf("Help" to "https://texthyper.com/help", "Privacy policy" to "https://texthyper.com/privacy").forEach { (title, url) ->
                ListItem(
                    headlineContent = { Text(title) },
                    modifier = Modifier.clickable { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) },
                )
            }

            HorizontalDivider(Modifier.padding(vertical = 12.dp), color = MaterialTheme.colorScheme.outlineVariant)
            ListItem(
                headlineContent = { Text("Sign out", color = MaterialTheme.colorScheme.error) },
                supportingContent = { Text("Removes downloaded articles from this device.") },
                modifier = Modifier.clickable { confirmSignOut = true },
            )
            Text(
                "Texthyper ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})",
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 24.dp),
            )
        }
    }

    if (confirmSignOut) {
        AlertDialog(
            onDismissRequest = { confirmSignOut = false },
            title = { Text("Sign out?") },
            text = {
                Text(
                    if (pending > 0) {
                        "$pending changes haven't synced yet and will be lost. Downloaded articles are removed from this device."
                    } else {
                        "Downloaded articles are removed from this device. Your library stays on the server."
                    },
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    confirmSignOut = false
                    scope.launch { container.signOut() }
                }) { Text("Sign out", color = MaterialTheme.colorScheme.error) }
            },
            dismissButton = { TextButton(onClick = { confirmSignOut = false }) { Text("Cancel") } },
        )
    }

    account?.let { signedIn ->
        if (confirmDelete) {
            DeleteAccountDialog(
                email = signedIn.email,
                onRequestCode = { container.api.requestDeletionCode() },
                onDelete = { code -> container.deleteAccount(code) },
                onDismiss = { confirmDelete = false },
            )
        }
    }
}

@Composable
private fun DeleteAccountDialog(
    email: String,
    onRequestCode: suspend () -> Unit,
    onDelete: suspend (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    var codeSent by remember { mutableStateOf(false) }
    var code by remember { mutableStateOf("") }
    var working by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val digits = code.filter(Char::isDigit)

    fun run(action: suspend () -> Unit) {
        working = true
        error = null
        scope.launch {
            try {
                action()
            } catch (e: ApiError) {
                error = e.message
            }
            working = false
        }
    }

    fun sendCode() = run {
        onRequestCode()
        code = ""
        codeSent = true
    }

    AlertDialog(
        onDismissRequest = { if (!working) onDismiss() },
        title = { Text("Delete your account?") },
        text = {
            Column {
                Text("Every article, highlight, note, folder and tag is deleted and all your devices are signed out. There is no undo.")
                if (codeSent) {
                    OutlinedTextField(
                        value = code,
                        onValueChange = { code = it },
                        label = { Text("Code") },
                        supportingText = { Text("We sent it to $email.") },
                        singleLine = true,
                        enabled = !working,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
                        modifier = Modifier.padding(top = 16.dp),
                    )
                    TextButton(enabled = !working, onClick = ::sendCode) { Text("Send a new code") }
                } else {
                    Text("To make sure it's you, we email a code to $email.", modifier = Modifier.padding(top = 12.dp))
                }
                error?.let {
                    Text(it, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(top = 8.dp))
                }
            }
        },
        confirmButton = {
            if (codeSent) {
                val ready = digits.length == 6 && !working
                TextButton(enabled = ready, onClick = { run { onDelete(digits) } }) {
                    Text("Delete account", color = if (ready) MaterialTheme.colorScheme.error else Color.Unspecified)
                }
            } else {
                TextButton(enabled = !working, onClick = ::sendCode) { Text(if (working) "Sending…" else "Email me a code") }
            }
        },
        dismissButton = { TextButton(enabled = !working, onClick = onDismiss) { Text("Cancel") } },
    )
}

private fun delayLabel(seconds: Int) = if (seconds == 0) "Never" else "$seconds seconds"

@Composable
private fun Group(title: String) {
    Text(
        title,
        style = MaterialTheme.typography.labelLarge,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(start = 16.dp, top = 24.dp, bottom = 4.dp),
    )
}
