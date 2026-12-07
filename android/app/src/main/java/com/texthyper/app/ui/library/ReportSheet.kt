package com.texthyper.app.ui.library

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItem
import androidx.compose.ui.graphics.Color
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.texthyper.app.BuildConfig
import com.texthyper.app.api.ApiClient
import com.texthyper.app.api.ApiError
import com.texthyper.app.api.ArticleReportInput
import kotlinx.coroutines.launch

/**
 * Tells the server an article came out wrong. Unlike the other sheets it
 * needs a connection: reports aren't queued for the next sync.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ReportSheet(api: ApiClient, articleId: String, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    var problem by remember { mutableStateOf<ArticleReportInput.Problem?>(null) }
    var comment by remember { mutableStateOf("") }
    var sending by remember { mutableStateOf(false) }
    var sent by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val details = comment.trim()
    val canSend = problem != null && (problem != ArticleReportInput.Problem.Other || details.isNotEmpty())

    fun send() {
        val chosen = problem ?: return
        sending = true
        error = null
        scope.launch {
            try {
                api.reportArticle(articleId, ArticleReportInput(chosen, details.ifEmpty { null }, BuildConfig.VERSION_NAME))
                sent = true
            } catch (e: ApiError) {
                error = when (e) {
                    ApiError.Offline -> "Sending a report needs a connection."
                    is ApiError.Unreachable -> "${e.message}. Try sending the report again later."
                    else -> e.message
                }
            }
            sending = false
        }
    }

    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        if (sent) {
            Column(
                Modifier.fillMaxWidth().padding(horizontal = 32.dp, vertical = 24.dp).navigationBarsPadding(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Icon(Icons.Outlined.CheckCircle, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(40.dp))
                Text("Thanks for the report", style = MaterialTheme.typography.titleLarge)
                Text(
                    "We'll look at this article and fix how Texthyper reads its site.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    textAlign = TextAlign.Center,
                )
                TextButton(onClick = onDismiss, modifier = Modifier.padding(top = 8.dp)) { Text("Done") }
            }
            return@ModalBottomSheet
        }
        // Above the keyboard, so Send can be scrolled to while typing.
        Column(Modifier.imePadding().verticalScroll(rememberScrollState()).padding(bottom = 16.dp).navigationBarsPadding()) {
            // Send sits in the header so the keyboard never covers it.
            Row(Modifier.fillMaxWidth().padding(start = 24.dp, end = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("Report a problem", style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
                Button(onClick = ::send, enabled = canSend && !sending, modifier = Modifier.testTag("report-send")) {
                    if (sending) CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp) else Text("Send")
                }
            }
            error?.let {
                Text(it, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(horizontal = 24.dp, vertical = 4.dp))
            }
            Text(
                "What's wrong?",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 24.dp, vertical = 8.dp),
            )
            Column(Modifier.selectableGroup()) {
                ArticleReportInput.Problem.entries.forEach { option ->
                    ListItem(
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        headlineContent = { Text(option.title) },
                        leadingContent = { RadioButton(selected = option == problem, onClick = null) },
                        modifier = Modifier.selectable(selected = option == problem, role = Role.RadioButton) { problem = option },
                    )
                }
            }
            OutlinedTextField(
                value = comment,
                onValueChange = { comment = it },
                label = { Text("Details") },
                placeholder = { Text(if (problem == ArticleReportInput.Problem.Other) "Tell us what's wrong" else "Which part looks off, and how (optional)") },
                minLines = 3,
                maxLines = 8,
                modifier = Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 8.dp).testTag("report-details"),
            )
        }
    }
}
