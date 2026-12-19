package com.texthyper.app.ui.reader

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Rect
import android.net.Uri
import android.view.ActionMode
import android.view.Menu
import android.view.MenuItem
import android.view.View
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.WebViewAssetLoader
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import com.texthyper.app.api.ApiClient
import com.texthyper.app.data.ArticleStorage
import java.io.ByteArrayInputStream
import kotlinx.coroutines.runBlocking

/**
 * Serves the reader's origin: the bundled `reader/` module and fonts under
 * `/assets/`, the bridge under `/bridge/`, and article images under
 * `/articles/<id>/images/<file>`, from the offline copy or, on first view,
 * fetched and kept.
 */
class ReaderAssets(
    context: Context,
    private val storage: ArticleStorage,
    private val api: ApiClient,
) {
    @Volatile
    var imageSources: Map<String, String> = emptyMap()

    private val loader = WebViewAssetLoader.Builder()
        .addPathHandler("/assets/", WebViewAssetLoader.AssetsPathHandler(context))
        .addPathHandler("/bridge/") { path ->
            if (path == "bridge.js") {
                WebResourceResponse("text/javascript", "utf-8", ByteArrayInputStream(ReaderPage.BRIDGE_JS.toByteArray()))
            } else {
                null
            }
        }
        .addPathHandler("/articles/") { path -> image(path) }
        .build()

    fun intercept(uri: Uri): WebResourceResponse? = loader.shouldInterceptRequest(uri)

    private fun image(path: String): WebResourceResponse? {
        val parts = path.split('/')
        if (parts.size != 3 || parts[1] != "images") return null
        val (articleId, _, fileName) = parts
        val file = storage.imageFile(articleId, fileName) ?: run {
            val remote = imageSources[fileName] ?: return null
            // Runs on WebView's IO thread, never the main thread.
            val bytes = runCatching { runBlocking { api.download(remote) } }.getOrNull() ?: return null
            storage.writeImage(bytes, remote, articleId)
            storage.imageFile(articleId, fileName) ?: return null
        }
        return WebResourceResponse(mimeType(fileName), null, file.inputStream())
    }

    private fun mimeType(name: String) = when (name.substringAfterLast('.', "")) {
        "png" -> "image/png"
        "gif" -> "image/gif"
        "webp" -> "image/webp"
        "svg" -> "image/svg+xml"
        "avif" -> "image/avif"
        "heic" -> "image/heic"
        else -> "image/jpeg"
    }
}

enum class SelectionAction { Highlight, Note }

/**
 * The article WebView. Adds Highlight and Note to the text selection menu
 * and passes the bridge's messages to [onMessage]. With [highlightsOnLift],
 * the menu has only those two, and a selection that ends without them is
 * handed to [onSelectionEnded] to become a highlight.
 */
@SuppressLint("SetJavaScriptEnabled", "ViewConstructor")
class ReaderWebView(context: Context, private val assets: ReaderAssets) : WebView(context) {
    var onMessage: (String) -> Unit = {}
    var onSelectionAction: (action: SelectionAction, done: () -> Unit) -> Unit = { _, done -> done() }
    var onOpenExternal: (Uri) -> Unit = {}
    var highlightsOnLift: () -> Boolean = { false }
    /**
     * Whether the selection is in the article body, as the page last said.
     * Only there does highlighting on lift take Copy and the rest away; the
     * title keeps the usual menu.
     */
    var selectionInArticle = false
        set(value) {
            if (field == value) return
            field = value
            actionMode?.invalidate()
        }
    private var actionMode: ActionMode? = null
    /** The selection was made or moved while highlighting on lift. */
    var onSelectionMoved: () -> Unit = {}
    /** The selection went away without Highlight or Note being picked. */
    var onSelectionEnded: () -> Unit = {}

    init {
        settings.javaScriptEnabled = true
        settings.allowFileAccess = false
        settings.allowContentAccess = false
        settings.domStorageEnabled = false
        settings.setSupportZoom(false)
        overScrollMode = View.OVER_SCROLL_IF_CONTENT_SCROLLS
        isVerticalScrollBarEnabled = false

        if (WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) {
            WebViewCompat.addWebMessageListener(this, "texthyperNative", setOf(ReaderPage.ORIGIN)) { _, message, _, _, _ ->
                message.data?.let { onMessage(it) }
            }
        }

        webViewClient = object : WebViewClient() {
            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? =
                assets.intercept(request.url)

            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                if (request.url.toString().startsWith(ReaderPage.ORIGIN)) return false
                onOpenExternal(request.url)
                return true
            }
        }
    }

    fun evaluate(script: String, result: (String?) -> Unit = {}) {
        evaluateJavascript(script) { value -> result(value?.takeUnless { it == "null" }) }
    }

    override fun startActionMode(callback: ActionMode.Callback, type: Int): ActionMode? =
        super.startActionMode(HighlightActions(callback), type)

    private inner class HighlightActions(private val wrapped: ActionMode.Callback) : ActionMode.Callback2() {
        /** Highlight or Note was picked, so the selection's end is not a highlight of its own. */
        private var picked = false

        override fun onCreateActionMode(mode: ActionMode, menu: Menu): Boolean {
            picked = false
            actionMode = mode
            val created = wrapped.onCreateActionMode(mode, menu)
            menu.add(Menu.NONE, ID_HIGHLIGHT, 0, "Highlight")
            menu.add(Menu.NONE, ID_NOTE, 1, "Note")
            onlyOurs(menu)
            return created
        }

        override fun onPrepareActionMode(mode: ActionMode, menu: Menu): Boolean {
            val changed = wrapped.onPrepareActionMode(mode, menu)
            onlyOurs(menu)
            return changed
        }

        /** Copy and the rest would end the selection, which highlights it. */
        private fun onlyOurs(menu: Menu) {
            if (!highlightsOnLift() || !selectionInArticle) return
            (menu.size() - 1 downTo 0).map { menu.getItem(it) }
                .filter { it.itemId != ID_HIGHLIGHT && it.itemId != ID_NOTE }
                .forEach { menu.removeItem(it.itemId) }
        }

        // The selection is read before the menu closes: closing it clears the selection.
        override fun onActionItemClicked(mode: ActionMode, item: MenuItem): Boolean = when (item.itemId) {
            ID_HIGHLIGHT -> {
                picked = true
                onSelectionAction(SelectionAction.Highlight) { mode.finish() }
                true
            }
            ID_NOTE -> {
                picked = true
                onSelectionAction(SelectionAction.Note) { mode.finish() }
                true
            }
            else -> wrapped.onActionItemClicked(mode, item)
        }

        override fun onDestroyActionMode(mode: ActionMode) {
            wrapped.onDestroyActionMode(mode)
            if (actionMode === mode) actionMode = null
            if (highlightsOnLift() && !picked) onSelectionEnded()
        }

        // Asked again whenever the selection moves, so the passage is known
        // before it goes away.
        override fun onGetContentRect(mode: ActionMode, view: View, outRect: Rect) {
            if (highlightsOnLift()) onSelectionMoved()
            if (wrapped is ActionMode.Callback2) wrapped.onGetContentRect(mode, view, outRect) else super.onGetContentRect(mode, view, outRect)
        }
    }

    private companion object {
        const val ID_HIGHLIGHT = 0x7e01
        const val ID_NOTE = 0x7e02
    }
}
