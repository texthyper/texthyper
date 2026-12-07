package com.texthyper.app.ui.signin

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texthyper.app.AppContainer
import com.texthyper.app.api.ApiError
import com.texthyper.app.api.FoundingOffer
import com.texthyper.app.auth.Session
import com.texthyper.app.ui.theme.BrandColors
import com.texthyper.app.ui.theme.WordMark
import java.io.IOException
import java.text.NumberFormat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun SignInScreen(container: AppContainer) {
    val scope = rememberCoroutineScope()
    var server by rememberSaveable { mutableStateOf(container.session.serverUrl) }
    var editingServer by rememberSaveable { mutableStateOf(false) }
    var email by rememberSaveable { mutableStateOf(container.session.previousAccount?.email.orEmpty()) }
    var code by rememberSaveable { mutableStateOf("") }
    var codeSent by rememberSaveable { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val codeFocus = remember { FocusRequester() }
    val offer by produceState<FoundingOffer?>(null) {
        value = try {
            withContext(Dispatchers.IO) { container.api.foundingOffer() }
        } catch (_: ApiError) {
            null
        } catch (_: IOException) {
            // The connection dropped halfway through the answer.
            null
        }
    }

    fun message(e: ApiError) = when (e) {
        ApiError.Offline -> "You're offline. Check your connection and try again."
        is ApiError.Unreachable -> "${e.message}. Check the server address or try again later."
        else -> e.message ?: "Something went wrong."
    }

    fun sendCode() {
        if (busy || !email.contains("@")) return
        scope.launch {
            busy = true
            error = null
            try {
                container.requestLoginCode(Session.normalize(server), email)
                server = container.session.serverUrl
                codeSent = true
                code = ""
            } catch (e: ApiError) {
                error = message(e)
            } finally {
                busy = false
            }
        }
    }

    fun signIn() {
        if (busy || code.length != 6) return
        scope.launch {
            busy = true
            error = null
            try {
                container.signIn(email, code)
            } catch (e: ApiError) {
                error = message(e)
                busy = false
            }
        }
    }

    Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
        Column(
            Modifier
                .fillMaxSize()
                .safeDrawingPadding()
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Column(Modifier.widthIn(max = 420.dp).fillMaxWidth().padding(top = 24.dp, bottom = 32.dp)) {
                WordMark(Modifier.padding(start = 7.dp))
                Text(
                    "Your library\nof good ideas.",
                    style = MaterialTheme.typography.displayLarge.copy(fontSize = 60.sp, lineHeight = 59.sp),
                    modifier = Modifier.padding(top = 56.dp).semantics { heading() },
                )
                Text(
                    if (codeSent) {
                        "We sent a code to $email. It works for ten minutes; check your spam folder if it is slow to arrive."
                    } else {
                        "Log in or sign up with your email. We'll send you a code, no password needed."
                    },
                    style = MaterialTheme.typography.bodyLarge.copy(fontSize = 17.sp, fontWeight = FontWeight.Medium),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(top = 24.dp, bottom = 24.dp),
                )
                if (!codeSent) {
                    Field(
                        value = email,
                        onValueChange = { email = it },
                        placeholder = "Email address",
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Go),
                        onSubmit = ::sendCode,
                        modifier = Modifier.testTag("email-field"),
                    )
                    if (editingServer) {
                        Field(
                            value = server,
                            onValueChange = { server = it },
                            placeholder = "Server",
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Go),
                            onSubmit = ::sendCode,
                            modifier = Modifier.padding(top = 12.dp).testTag("server-field"),
                        )
                    }
                } else {
                    Field(
                        value = code,
                        onValueChange = { input ->
                            code = input.filter(Char::isDigit).take(6)
                            if (code.length == 6) signIn()
                        },
                        placeholder = "Code",
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword, imeAction = ImeAction.Done),
                        onSubmit = ::signIn,
                        modifier = Modifier.focusRequester(codeFocus).testTag("code-field"),
                    )
                    LaunchedEffect(Unit) { codeFocus.requestFocus() }
                }
                error?.let {
                    Text(it, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(top = 12.dp).testTag("sign-in-error"))
                }
                // Stays yellow while there is nothing to submit yet, as on the web.
                Button(
                    onClick = { if (codeSent) signIn() else sendCode() },
                    enabled = !busy && if (codeSent) code.length == 6 else email.contains("@"),
                    colors = ButtonDefaults.buttonColors(
                        containerColor = BrandColors.yellow,
                        contentColor = BrandColors.onYellow,
                        disabledContainerColor = BrandColors.yellow,
                        disabledContentColor = BrandColors.onYellow,
                    ),
                    modifier = Modifier.fillMaxWidth().padding(top = 12.dp).height(54.dp).testTag(if (codeSent) "sign-in" else "send-code"),
                ) {
                    if (busy) Progress() else Text(if (codeSent) "Log in" else "Continue", style = MaterialTheme.typography.titleMedium.copy(fontSize = 17.sp))
                }
                if (codeSent) {
                    Column(Modifier.padding(top = 12.dp)) {
                        TextButton(onClick = ::sendCode, enabled = !busy, contentPadding = PaddingValues(0.dp)) { Text("Send a new code") }
                        TextButton(
                            onClick = {
                                codeSent = false
                                error = null
                            },
                            enabled = !busy,
                            contentPadding = PaddingValues(0.dp),
                        ) { Text("Use a different email") }
                    }
                } else {
                    val small = MaterialTheme.typography.bodyMedium.copy(fontSize = 15.sp, lineHeight = 22.sp, fontWeight = FontWeight.Medium)
                    Text("New here? The same form makes your account.${offerText(offer)}", style = small, modifier = Modifier.padding(top = 24.dp))
                    Text(agreement, style = small, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 12.dp))
                    if (!editingServer) {
                        TextButton(onClick = { editingServer = true }, contentPadding = PaddingValues(0.dp), modifier = Modifier.padding(top = 12.dp)) {
                            Text(
                                "Server: ${server.removePrefix("https://").removePrefix("http://")}",
                                style = MaterialTheme.typography.labelMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                }
            }
        }
    }
}

private fun offerText(offer: FoundingOffer?) =
    if (offer?.open == true) " Free for the first ${NumberFormat.getIntegerInstance().format(offer.limit)} accounts." else ""

private val agreement = buildAnnotatedString {
    val link = TextLinkStyles(SpanStyle(textDecoration = TextDecoration.Underline))
    append("By continuing, you agree to the ")
    withLink(LinkAnnotation.Url("https://texthyper.com/terms", link)) { append("Terms") }
    append(" and ")
    withLink(LinkAnnotation.Url("https://texthyper.com/privacy", link)) { append("Privacy Policy") }
    append(".")
}

@Composable
private fun Field(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    keyboardOptions: KeyboardOptions,
    onSubmit: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val style = MaterialTheme.typography.bodyLarge.copy(fontSize = 17.sp)
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        placeholder = { Text(placeholder, style = style) },
        singleLine = true,
        textStyle = style,
        shape = RoundedCornerShape(13.dp),
        colors = OutlinedTextFieldDefaults.colors(unfocusedBorderColor = MaterialTheme.colorScheme.outlineVariant),
        keyboardOptions = keyboardOptions,
        keyboardActions = KeyboardActions(onAny = { onSubmit() }),
        modifier = modifier.fillMaxWidth().semantics { contentDescription = placeholder },
    )
}

@Composable
private fun Progress() {
    CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = BrandColors.onYellow)
}
