package com.texthyper.app.ui.reader

import android.content.Context
import android.net.Uri
import android.view.HapticFeedbackConstants
import com.texthyper.app.AppContainer
import com.texthyper.app.api.ApiError
import com.texthyper.app.api.ApiJson
import com.texthyper.app.api.ArticlePatch
import com.texthyper.app.api.HighlightInput
import com.texthyper.app.api.PositionSelector
import com.texthyper.app.api.ProgressDto
import com.texthyper.app.api.QuoteSelector
import com.texthyper.app.data.Article
import com.texthyper.app.data.Highlight
import java.time.Instant
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject

sealed interface ReaderLoad {
    data object Loading : ReaderLoad
    data object Ready : ReaderLoad
    data class Unavailable(val message: String) : ReaderLoad
}

/**
 * Drives one article's WebView: loads the page, paints highlights through the
 * shared module, turns selections into highlights and saves the reading
 * position. Lives as long as the reader screen.
 */
class ReaderController(
    context: Context,
    private val container: AppContainer,
    val articleId: String,
    private val scope: CoroutineScope,
    private val systemDark: () -> Boolean,
    private val scrollToHighlightOnOpen: String?,
) {
    private val assets = ReaderAssets(context.applicationContext, container.storage, container.api)
    val webView = ReaderWebView(context, assets)

    private val _load = MutableStateFlow<ReaderLoad>(ReaderLoad.Loading)
    val load: StateFlow<ReaderLoad> = _load.asStateFlow()

    private val _orphaned = MutableStateFlow<Set<String>>(emptySet())
    val orphaned: StateFlow<Set<String>> = _orphaned.asStateFlow()

    private val _tappedHighlight = MutableStateFlow<HighlightSheetRequest?>(null)
    val tappedHighlight: StateFlow<HighlightSheetRequest?> = _tappedHighlight.asStateFlow()

    private val _fraction = MutableStateFlow(0.0)
    val fraction: StateFlow<Double> = _fraction.asStateFlow()

    var onOpenLink: (Uri) -> Unit = {}

    private var article: Article? = null
    private var pageReady = false
    private var restored = false
    private var painted = emptySet<String>()
    private var latestHighlights = emptyList<Highlight>()
    private var latestTitle: String? = null
    private var progressJob: Job? = null
    /** While highlighting on lift: the passage selected, stored once the selection ends. */
    private var pendingSelection: Pair<QuoteSelector, PositionSelector>? = null

    init {
        webView.onMessage = ::handle
        webView.onSelectionAction = ::createFromSelection
        webView.onOpenExternal = { onOpenLink(it) }
        webView.highlightsOnLift = { container.readerSettings.settings.value.highlightOnLift }
        webView.onSelectionMoved = ::followSelection
        webView.onSelectionEnded = ::commitSelection
    }

    suspend fun open(article: Article) {
        this.article = article
        _fraction.value = article.progressFraction
        var html = withContext(Dispatchers.IO) { container.storage.content(article.id) }
        if (html == null || article.needsContentDownload) {
            try {
                container.syncEngine.downloadContent(article.id)
                html = withContext(Dispatchers.IO) { container.storage.content(article.id) }
            } catch (e: ApiError) {
                if (html == null) {
                    _load.value = ReaderLoad.Unavailable(
                        when {
                            article.isPending -> "This article is still being saved. It will appear here once the server has fetched it."
                            article.isFailed -> article.errorMessage ?: "The server couldn't fetch this article."
                            e == ApiError.Offline -> "This article hasn't been downloaded yet. Connect to the internet to read it."
                            e is ApiError.Unreachable -> "This article hasn't been downloaded yet. ${e.message}, so try again later."
                            else -> e.message ?: "Couldn't load this article."
                        },
                    )
                    return
                }
            }
        }
        if (html == null) {
            _load.value = ReaderLoad.Unavailable(
                if (article.isPending) "This article is still being saved. It will appear here once the server has fetched it." else "Nothing to show yet.",
            )
            return
        }
        val current = container.db.library().article(article.id) ?: article
        this.article = current
        val settings = container.readerSettings.settings.value.toJs(systemDark())
        assets.imageSources = ReaderPage.imageSources(html + ReaderPage.video(current))
        webView.loadDataWithBaseURL(ReaderPage.baseUrl(article.id), ReaderPage.html(current, html, settings), "text/html", "utf-8", null)
    }

    fun applySettings(settings: ReaderSettings) {
        if (pageReady) webView.evaluate("window.texthyper.applySettings(${settings.toJs(systemDark())})")
    }

    fun highlightsChanged(highlights: List<Highlight>) {
        latestHighlights = highlights
        if (pageReady) paint(highlights)
    }

    fun titleChanged(title: String) {
        latestTitle = title
        if (pageReady) showTitle(title)
    }

    private fun showTitle(title: String) = webView.evaluate("document.querySelector('.th-title').textContent = ${quoted(title)}")

    private fun paint(highlights: List<Highlight>) {
        val ids = highlights.map { it.id }.toSet()
        (painted - ids).forEach { webView.evaluate("window.texthyper.remove(${quoted(it)})") }
        painted = ids
        val payload = JsonArray(highlights.map { it.toJs() })
        webView.evaluate("JSON.stringify(window.texthyper.paintAll($payload))") { result ->
            val decoded = result?.let { runCatching { ApiJson.parseToJsonElement(ApiJson.decodeFromString<String>(it)).jsonObject }.getOrNull() }
            _orphaned.value = decoded?.filterValues { (it as? JsonObject)?.get("orphaned")?.jsonPrimitive?.booleanOrNull == true }?.keys.orEmpty()
        }
        // Painting anew drops the outline of the highlight whose sheet is open.
        _tappedHighlight.value?.resolve(highlights)?.let { webView.evaluate("window.texthyper.setActive(${quoted(it.id)})") }
    }

    private fun handle(message: String) {
        val json = runCatching { ApiJson.parseToJsonElement(message).jsonObject }.getOrNull() ?: return
        when (json["type"]?.jsonPrimitive?.content) {
            "ready" -> {
                pageReady = true
                _load.value = ReaderLoad.Ready
                latestTitle?.let(::showTitle)
                paint(latestHighlights)
                restorePosition()
            }
            "progress" -> {
                val fraction = json["fraction"]?.jsonPrimitive?.doubleOrNull ?: return
                val position = json["position"]?.jsonPrimitive?.intOrNull
                _fraction.value = fraction
                if (restored) saveProgress(fraction, position)
            }
            "highlightTapped" -> {
                val id = json["id"]?.jsonPrimitive?.content ?: return
                val highlight = latestHighlights.firstOrNull { it.id == id } ?: return
                webView.evaluate("window.texthyper.setActive(${quoted(id)})")
                _tappedHighlight.value = HighlightSheetRequest(highlight, editNote = false)
            }
            "openLink" -> json["url"]?.jsonPrimitive?.content?.let { onOpenLink(Uri.parse(it)) }
            "paragraphDoubleTapped" -> {
                val quote = json["quote"]?.let { ApiJson.decodeFromJsonElement(QuoteSelector.serializer(), it) } ?: return
                val position = json["position"]?.let { ApiJson.decodeFromJsonElement(PositionSelector.serializer(), it) } ?: return
                highlightParagraph(quote, position)
            }
        }
    }

    private fun restorePosition() {
        val article = article ?: return
        when {
            scrollToHighlightOnOpen != null -> webView.evaluate("window.texthyper.scrollToHighlight(${quoted(scrollToHighlightOnOpen)})")
            article.progressFraction <= 0.0 -> Unit
            article.progressPosition != null && article.progressFraction < 0.995 ->
                webView.evaluate("window.texthyper.scrollToPosition(${article.progressPosition})")
            article.progressFraction > 0 -> webView.evaluate("window.texthyper.scrollToFraction(${article.progressFraction})")
        }
        scope.launch {
            // Scroll events from restoring are not reading.
            delay(1_000)
            restored = true
        }
    }

    private fun saveProgress(fraction: Double, position: Int?) {
        progressJob?.cancel()
        progressJob = scope.launch {
            delay(1_500)
            container.changes.patch(articleId, ArticlePatch(progress = ProgressDto(fraction, position, Instant.now())))
            container.requestSync(delayMillis = 10_000)
        }
    }

    private fun currentSelection(result: (Pair<QuoteSelector, PositionSelector>?) -> Unit) {
        webView.evaluate("JSON.stringify(window.texthyper.currentSelection())") { value ->
            val selectors = value
                ?.let { runCatching { ApiJson.decodeFromString<String>(it) }.getOrNull() }
                ?.takeUnless { it == "null" }
                ?.let { runCatching { ApiJson.parseToJsonElement(it).jsonObject }.getOrNull() }
            result(
                selectors?.let {
                    ApiJson.decodeFromJsonElement(QuoteSelector.serializer(), it.getValue("quote")) to
                        ApiJson.decodeFromJsonElement(PositionSelector.serializer(), it.getValue("position"))
                },
            )
        }
    }

    /** Called with the selection menu still open; [done] closes it. */
    private fun createFromSelection(action: SelectionAction, done: () -> Unit) {
        currentSelection { selection ->
            done()
            pendingSelection = null
            val (quote, position) = selection ?: return@currentSelection
            webView.evaluate("window.texthyper.clearSelection()")
            scope.launch {
                val highlight = store(quote, position)
                if (action == SelectionAction.Note) {
                    _tappedHighlight.value = HighlightSheetRequest(highlight, editNote = true)
                }
            }
        }
    }

    /**
     * A double tap: the whole paragraph, in the colour last picked, with its
     * sheet open so Delete is one tap away. One already there just opens.
     */
    private fun highlightParagraph(quote: QuoteSelector, position: PositionSelector) {
        webView.evaluate("window.texthyper.clearSelection()")
        pendingSelection = null
        scope.launch {
            val highlight = store(quote, position)
            webView.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
            // Painted now rather than when the list of highlights catches up, so it can show as active.
            webView.evaluate("window.texthyper.paint(${highlight.toJs()})")
            webView.evaluate("window.texthyper.setActive(${quoted(highlight.id)})")
            _tappedHighlight.value = HighlightSheetRequest(highlight, editNote = false)
        }
    }

    private fun followSelection() {
        currentSelection { selection ->
            webView.selectionInArticle = selection != null
            if (selection != null) pendingSelection = selection
        }
    }

    /**
     * The menu went away without Highlight or Note. The page answers in
     * order, so asking once more lets the reads still on their way land
     * first (a handle let go just before the tap). A selection that is
     * still there was only the menu restarting, not the selection ending.
     */
    private fun commitSelection() {
        currentSelection { selection ->
            if (selection != null) return@currentSelection
            webView.selectionInArticle = false
            val (quote, position) = pendingSelection ?: return@currentSelection
            pendingSelection = null
            // On the app's scope: leaving the reader ends the selection, and the screen's scope with it.
            container.scope.launch { store(quote, position) }
        }
    }

    /** A new highlight, or the one already over exactly this passage. */
    private suspend fun store(quote: QuoteSelector, position: PositionSelector): Highlight {
        latestHighlights.firstOrNull { it.positionStart == position.start && it.positionEnd == position.end }?.let { return it }
        val color = container.readerSettings.settings.value.highlightColor
        val highlight = container.changes.createHighlight(articleId, HighlightInput(quote, position, article?.contentVersion.orEmpty(), color = color))
        container.requestSync()
        return highlight
    }

    fun dismissHighlight() {
        _tappedHighlight.value = null
        webView.evaluate("window.texthyper.setActive(null)")
    }

    fun showHighlight(id: String) {
        webView.evaluate("window.texthyper.scrollToHighlight(${quoted(id)})")
        webView.evaluate("window.texthyper.setActive(${quoted(id)})")
    }

    fun updateHighlight(id: String, color: String? = null, comment: String? = null) {
        if (color != null) container.readerSettings.update { it.copy(highlightColor = color) }
        scope.launch {
            container.changes.updateHighlight(id, color = color, comment = comment?.takeIf { it.isNotBlank() }, clearComment = comment != null && comment.isBlank())
            container.requestSync()
        }
    }

    fun deleteHighlight(id: String) {
        dismissHighlight()
        scope.launch {
            container.changes.deleteHighlight(id)
            container.requestSync()
        }
    }

    fun destroy() {
        progressJob?.cancel()
        webView.destroy()
    }

    private fun quoted(text: String) = ApiJson.encodeToString(text)
}

/**
 * Which highlight's sheet is open. A new highlight gets its server id when it
 * uploads, possibly while its sheet is open; the position finds it again.
 */
data class HighlightSheetRequest(val id: String, val editNote: Boolean, val start: Int, val end: Int) {
    constructor(highlight: Highlight, editNote: Boolean) : this(highlight.id, editNote, highlight.positionStart, highlight.positionEnd)

    fun resolve(highlights: List<Highlight>): Highlight? =
        highlights.firstOrNull { it.id == id } ?: highlights.firstOrNull { it.positionStart == start && it.positionEnd == end }
}

private fun Highlight.toJs(): JsonObject = buildJsonObject {
    put("id", id)
    putJsonObject("quote") {
        put("exact", quoteExact)
        put("prefix", quotePrefix)
        put("suffix", quoteSuffix)
    }
    putJsonObject("position") {
        put("start", positionStart)
        put("end", positionEnd)
    }
    put("content_version", contentVersion)
    put("color", color)
    put("comment", comment.orEmpty())
}
