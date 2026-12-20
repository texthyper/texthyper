package com.texthyper.app.ui.whatsnew

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.provider.Settings
import android.widget.VideoView
import androidx.activity.compose.LocalActivity
import androidx.annotation.RawRes
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import androidx.core.view.WindowCompat
import com.google.android.play.core.ktx.launchReview
import com.google.android.play.core.ktx.requestReview
import com.google.android.play.core.review.ReviewManagerFactory
import com.texthyper.app.R
import com.texthyper.app.api.PromptEvent
import com.texthyper.app.ui.theme.BrandColors
import kotlinx.coroutines.launch

/**
 * After a major update, full screen: a page per new feature with a short clip
 * of it, then a page asking for a review. Everyone gets the same review page,
 * with no "are you enjoying it?" gate in front. Every page closes with the X
 * or Back.
 */
@Composable
fun WhatsNewScreen(
    release: WhatsNew.Release,
    asksForReview: Boolean,
    store: WhatsNewStore,
    record: (PromptEvent.Prompt, PromptEvent.Name) -> Unit,
    onDismiss: () -> Unit,
) {
    // Fixed when the screen opens: tapping Rate starts the cooldown, which
    // mustn't take the review page away while it's showing.
    val withReview = rememberSaveable { asksForReview }
    val pageCount = release.items.size + if (withReview) 1 else 0
    val pager = rememberPagerState { pageCount }
    val scope = rememberCoroutineScope()
    val palette = if (MaterialTheme.colorScheme.background.luminance() < 0.5f) Palette.Dark else Palette.Light

    // Saveable, so turning the phone doesn't count it again.
    var counted by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        if (!counted) record(PromptEvent.Prompt.WhatsNew, PromptEvent.Name.Shown)
        counted = true
    }
    var reviewCounted by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(pager.currentPage) {
        if (withReview && pager.currentPage == release.items.size && !reviewCounted) {
            record(PromptEvent.Prompt.Review, PromptEvent.Name.Shown)
            reviewCounted = true
        }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        val window = (LocalView.current.parent as? DialogWindowProvider)?.window
        SideEffect {
            window?.let { WindowCompat.getInsetsController(it, it.decorView).isAppearanceLightStatusBars = !palette.glows }
        }
        CompositionLocalProvider(LocalPalette provides palette) {
            Box(
                Modifier
                    .fillMaxSize()
                    .background(palette.background)
                    .then(if (palette.glows) Modifier.background(Glow) else Modifier),
            ) {
                Column(Modifier.fillMaxSize().safeDrawingPadding()) {
                    HorizontalPager(pager, Modifier.weight(1f)) { page ->
                        if (page < release.items.size) {
                            FeaturePage(release.version, release.items[page], isCurrent = pager.currentPage == page)
                        } else {
                            ReviewPage(store, record, onDismiss)
                        }
                    }
                    if (pager.currentPage < release.items.size) {
                        Column(
                            Modifier.fillMaxWidth().padding(horizontal = 24.dp).padding(bottom = 16.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            Dots(pageCount, pager.currentPage)
                            val isLast = pager.currentPage == pageCount - 1
                            PrimaryButton(if (isLast) "Start reading" else "Continue", Modifier.padding(top = 20.dp)) {
                                if (isLast) onDismiss() else scope.launch { pager.animateScrollToPage(pager.currentPage + 1) }
                            }
                        }
                    }
                }
                IconButton(
                    onClick = onDismiss,
                    modifier = Modifier.align(Alignment.TopEnd).safeDrawingPadding().padding(8.dp),
                ) {
                    Icon(Icons.Outlined.Close, contentDescription = "Close", tint = palette.ink)
                }
            }
        }
    }
}

@Composable
private fun FeaturePage(version: String, item: WhatsNew.Item, isCurrent: Boolean) {
    val palette = LocalPalette.current
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp).padding(top = 56.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            "New in $version",
            style = MaterialTheme.typography.labelLarge,
            fontWeight = FontWeight.SemiBold,
            color = palette.pillText,
            modifier = Modifier.background(palette.pillFill, CircleShape).padding(horizontal = 12.dp, vertical = 5.dp),
        )
        LoopingVideo(
            item.video,
            isPlaying = isCurrent,
            modifier = Modifier
                .padding(top = 28.dp)
                .widthIn(max = 480.dp)
                .fillMaxWidth()
                .aspectRatio(720f / 644f)
                .clip(RoundedCornerShape(28.dp))
                .border(BorderStroke(palette.frameWidth, palette.frame), RoundedCornerShape(28.dp)),
        )
        Text(
            item.title,
            style = MaterialTheme.typography.displaySmall,
            color = palette.ink,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 32.dp).semantics { heading() },
        )
        Text(
            item.text,
            style = MaterialTheme.typography.bodyLarge,
            color = palette.muted,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 10.dp).widthIn(max = 480.dp),
        )
    }
}

/**
 * The review ask, from Marc. The first tap asks for Play's own review card;
 * since Play doesn't say whether it showed, the button then becomes "Write a
 * review", which opens the app's Play Store page.
 */
@Composable
private fun ReviewPage(store: WhatsNewStore, record: (PromptEvent.Prompt, PromptEvent.Name) -> Unit, onDismiss: () -> Unit) {
    val palette = LocalPalette.current
    val context = LocalContext.current
    val activity = LocalActivity.current
    val scope = rememberCoroutineScope()
    var askedThisTime by rememberSaveable { mutableStateOf(false) }
    var noMailApp by rememberSaveable { mutableStateOf(false) }
    val writesReview = askedThisTime || !WhatsNew.usesSystemReview(store.reviewRequestedAt)

    Column(Modifier.fillMaxSize()) {
        Column(
            Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp, vertical = 56.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                repeat(5) { Icon(Icons.Filled.Star, contentDescription = null, tint = palette.laurels, modifier = Modifier.size(36.dp)) }
            }
            Text(
                "Help Texthyper grow",
                style = MaterialTheme.typography.displaySmall,
                color = palette.ink,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 20.dp).semantics { heading() },
            )
            Note(Modifier.padding(top = 28.dp))
            WhatsNew.quotes.forEach { quote ->
                Column(
                    Modifier
                        .padding(top = 12.dp)
                        .widthIn(max = 480.dp)
                        .fillMaxWidth()
                        .background(palette.noteFill, RoundedCornerShape(20.dp))
                        .border(BorderStroke(palette.frameWidth, palette.noteRing), RoundedCornerShape(20.dp))
                        .padding(16.dp),
                ) {
                    Text("“${quote.text}”", style = MaterialTheme.typography.bodyLarge, color = palette.noteInk)
                    Text(quote.name, style = MaterialTheme.typography.bodySmall, color = palette.noteMuted, modifier = Modifier.padding(top = 6.dp))
                }
            }
        }
        Column(
            Modifier.fillMaxWidth().padding(horizontal = 24.dp).padding(bottom = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            TextButton(onClick = {
                record(PromptEvent.Prompt.Review, PromptEvent.Name.Feedback)
                noMailApp = !Feedback.send(context)
            }) {
                Text("Not happy? Send feedback", color = palette.muted, fontWeight = FontWeight.Medium)
            }
            PrimaryButton(
                if (writesReview) "Write a review" else "Rate Texthyper",
                Modifier.padding(top = 4.dp).animateContentSize(),
            ) {
                store.reviewRatedAt = System.currentTimeMillis()
                if (writesReview) {
                    record(PromptEvent.Prompt.Review, PromptEvent.Name.Rated)
                    openPlayStore(context)
                    onDismiss()
                } else {
                    record(PromptEvent.Prompt.Review, PromptEvent.Name.Requested)
                    val now = System.currentTimeMillis()
                    store.reviewRequestedAt = store.reviewRequestedAt.filter { now - it < WhatsNew.YEAR_MILLIS } + now
                    scope.launch {
                        activity?.let { launchPlayReview(it) }
                        askedThisTime = true
                    }
                }
            }
        }
    }

    if (noMailApp) {
        val clipboard = LocalClipboardManager.current
        AlertDialog(
            onDismissRequest = { noMailApp = false },
            title = { Text("No mail app") },
            text = { Text("Send your feedback to ${Feedback.ADDRESS} from any email account.") },
            confirmButton = {
                TextButton(onClick = {
                    clipboard.setText(AnnotatedString(Feedback.ADDRESS))
                    noMailApp = false
                }) { Text("Copy address") }
            },
            dismissButton = { TextButton(onClick = { noMailApp = false }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun Note(modifier: Modifier = Modifier) {
    val palette = LocalPalette.current
    Column(
        modifier
            .widthIn(max = 480.dp)
            .fillMaxWidth()
            .background(palette.noteFill, RoundedCornerShape(22.dp))
            .border(BorderStroke(palette.frameWidth, palette.noteRing), RoundedCornerShape(22.dp))
            .padding(18.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Image(
                painterResource(R.drawable.marc),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.size(36.dp).clip(CircleShape),
            )
            Column(Modifier.padding(start = 10.dp)) {
                Text("Marc", style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold, color = palette.noteInk)
                Text("Maker of Texthyper", style = MaterialTheme.typography.bodySmall, color = palette.noteMuted)
            }
        }
        Text(
            "Texthyper is free, so a review is the best way to support it. It also helps other readers find it. Thanks for reading with it.",
            style = MaterialTheme.typography.bodyLarge,
            color = palette.noteInk,
            modifier = Modifier.padding(top = 12.dp),
        )
    }
}

@Composable
private fun Dots(count: Int, current: Int) {
    val palette = LocalPalette.current
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        repeat(count) { index ->
            val width by animateDpAsState(if (index == current) 20.dp else 8.dp, label = "dot")
            Box(
                Modifier
                    .size(width = width, height = 8.dp)
                    .background(if (index == current) palette.ink else palette.ink.copy(alpha = 0.25f), CircleShape),
            )
        }
    }
}

@Composable
private fun PrimaryButton(title: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val palette = LocalPalette.current
    Button(
        onClick = onClick,
        colors = ButtonDefaults.buttonColors(containerColor = palette.buttonFill, contentColor = palette.buttonText),
        modifier = modifier.fillMaxWidth().widthIn(max = 480.dp),
    ) {
        Text(title, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(vertical = 8.dp))
    }
}

/**
 * A muted clip from the app, looping while its page is on screen. It never
 * takes audio focus, so music keeps playing. With animations turned off, it
 * holds still on the finished result.
 */
@Composable
private fun LoopingVideo(@RawRes video: Int, isPlaying: Boolean, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val still = remember { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    Box(modifier.background(Color.White)) {
        AndroidView(
            factory = { ctx ->
                VideoView(ctx).apply {
                    setAudioFocusRequest(AudioManager.AUDIOFOCUS_NONE)
                    setVideoURI(Uri.parse("android.resource://${ctx.packageName}/$video"))
                    setOnPreparedListener { player ->
                        player.isLooping = true
                        player.setVolume(0f, 0f)
                        if (still) seekTo(player.duration - 100)
                    }
                }
            },
            update = { view ->
                if (isPlaying && !still) {
                    view.start()
                } else if (!still) {
                    view.pause()
                    view.seekTo(0)
                }
            },
            onRelease = { it.stopPlayback() },
            modifier = Modifier.fillMaxSize(),
        )
    }
}

/** Google Play's own review card, over the app. Play decides whether it shows. */
private suspend fun launchPlayReview(activity: Activity) {
    runCatching {
        val manager = ReviewManagerFactory.create(activity)
        manager.launchReview(activity, manager.requestReview())
    }
}

private fun openPlayStore(context: Context) {
    val id = context.packageName
    try {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$id")))
    } catch (_: ActivityNotFoundException) {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$id")))
    }
}

/**
 * The homepage's look: the highlighter's yellow, full bleed, with black ink
 * and black-outlined cards. In the dark the page stays black and the yellow
 * comes back as the accent, as on the website.
 */
private data class Palette(
    val background: Color,
    val ink: Color,
    val muted: Color,
    val buttonFill: Color,
    val buttonText: Color,
    val pillFill: Color,
    val pillText: Color,
    val frame: Color,
    val frameWidth: Dp,
    val noteFill: Color,
    val noteRing: Color,
    val noteInk: Color,
    val noteMuted: Color,
    val laurels: Color,
    val glows: Boolean,
) {
    companion object {
        val Light = Palette(
            background = BrandColors.yellow, ink = BrandColors.onYellow, muted = Color(0xFF4A4000),
            buttonFill = BrandColors.onYellow, buttonText = Color.White, pillFill = BrandColors.onYellow, pillText = BrandColors.yellow,
            frame = BrandColors.onYellow, frameWidth = 1.5.dp, noteFill = Color.White, noteRing = BrandColors.onYellow,
            noteInk = BrandColors.onYellow, noteMuted = Color(0xFF6B6B6B), laurels = BrandColors.onYellow, glows = false,
        )
        val Dark = Palette(
            background = Color.Black, ink = Color.White, muted = Color(0xFF9E9E9E),
            buttonFill = BrandColors.yellow, buttonText = BrandColors.onYellow, pillFill = BrandColors.yellow, pillText = BrandColors.onYellow,
            frame = Color.White.copy(alpha = 0.16f), frameWidth = 1.dp, noteFill = BrandColors.yellow.copy(alpha = 0.14f),
            noteRing = BrandColors.yellow.copy(alpha = 0.45f), noteInk = Color.White, noteMuted = Color(0xFF9E9E9E),
            laurels = BrandColors.yellow, glows = true,
        )
    }
}

private val LocalPalette = staticCompositionLocalOf { Palette.Light }

/** In the dark, a soft yellow light from the bottom of the screen. */
private val Glow = Brush.verticalGradient(0.55f to Color.Transparent, 1f to BrandColors.yellow.copy(alpha = 0.22f))
