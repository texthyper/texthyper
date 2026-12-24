package com.texthyper.app.ui.reader

import com.texthyper.app.data.Article
import com.texthyper.app.data.ArticleStorage
import com.texthyper.app.data.YouTubeVideo
import java.text.DateFormat
import java.util.Date
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/**
 * The HTML document the reader shows: our stylesheet around the article's
 * `content_html`, plus the shared `reader/` module and a bridge to native
 * code. Everything is served from [ORIGIN] by [ReaderAssets].
 */
object ReaderPage {
    const val ORIGIN = "https://appassets.androidplatform.net"

    fun baseUrl(articleId: String) = "$ORIGIN/articles/$articleId/"

    private val imageSource = Regex("""(<img\b[^>]*?\bsrc\s*=\s*)(["'])(https?://[^"']+)\2""", RegexOption.IGNORE_CASE)
    private val srcset = Regex("""\s(srcset|sizes)\s*=\s*(["'])[^"']*\2""", RegexOption.IGNORE_CASE)

    fun html(article: Article, contentHtml: String, settings: JsonObject): String {
        val byline = buildList {
            article.author?.takeIf { it.isNotBlank() && !it.equals(article.domain, ignoreCase = true) }?.let { add("By ${escape(it)}") }
            add(escape(article.domain))
            article.publishedAt?.let { add(escape(DateFormat.getDateInstance(DateFormat.LONG).format(Date(it)))) }
        }.joinToString(" · ")
        val theme = (settings["theme"] as? JsonPrimitive)?.content ?: "light"
        return """
            <!DOCTYPE html>
            <html lang="en" data-theme="${escape(theme)}">
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
            <link rel="stylesheet" href="/assets/reader/reader.css">
            <style>$STYLESHEET</style>
            <style>${initialStyle(settings)}</style>
            </head>
            <body>
            <main>
            <header class="th-header">
              <h1 class="th-title">${escape(article.title)}</h1>
              <p class="th-byline">$byline</p>
            </header>
            ${rewriteImages(video(article))}
            <article id="article">${rewriteImages(contentHtml)}</article>
            <footer class="th-footer"><a href="${escape(article.url)}">View original</a></footer>
            </main>
            <script>
            window.TEXTHYPER_SETTINGS = $settings;
            window.TEXTHYPER_CONTENT_VERSION = ${JsonPrimitive(article.contentVersion.orEmpty())};
            </script>
            <script type="module" src="/bridge/bridge.js"></script>
            </body>
            </html>
        """.trimIndent()
    }

    /**
     * A saved YouTube video: its thumbnail with a play button, above the
     * description. A link, so the page's link handler opens it in YouTube.
     * Outside `#article`, where highlights are anchored. Empty for anything
     * that isn't a video.
     */
    fun video(article: Article): String {
        val video = YouTubeVideo.from(article.url) ?: return ""
        return """<a class="th-video" href="${escape(video.watchUrl)}" aria-label="Play on YouTube">""" +
            """<img src="${escape(video.thumbnailUrl(article.leadImageUrl))}" alt="" """ +
            """onerror="this.onerror = null; this.src = '${escape(video.youTubeThumbnailUrl)}'">""" +
            """<span class="th-video-play" aria-hidden="true">$PLAY_ICON</span></a>"""
    }

    // Heroicons play, solid.
    private const val PLAY_ICON =
        """<svg viewBox="0 0 24 24" fill="currentColor"><path fill-rule="evenodd" d="M4.5 5.653c0-1.427 1.529-2.33 2.779-1.643l11.54 6.347c1.295.712 1.295 2.573 0 3.286L7.28 19.99c-1.25.687-2.779-.217-2.779-1.643V5.653Z" clip-rule="evenodd"/></svg>"""

    /**
     * Every remote image goes through `images/<file>`: [ReaderAssets] serves
     * the offline copy, or fetches and keeps it on first view. The remote
     * addresses are recorded in [imageSources] for that.
     */
    fun rewriteImages(html: String): String =
        imageSource.replace(srcset.replace(html, "")) { match ->
            val (prefix, quote, url) = match.destructured
            "$prefix$quote${"images/" + ArticleStorage.fileName(url.replace("&amp;", "&"))}$quote"
        }

    /** File name → remote URL for the images in [html]. */
    fun imageSources(html: String): Map<String, String> =
        ArticleStorage.imageUrls(html).associateBy { ArticleStorage.fileName(it) }

    /** The settings as root variables, so the first paint already has the right face and size. */
    private fun initialStyle(settings: JsonObject): String {
        fun value(key: String) = (settings[key] as? JsonPrimitive)?.content?.filterNot { it in "{}<>;" }
        val declarations = listOfNotNull(
            value("fontFamily")?.let { "--th-font: $it" },
            value("fontSize")?.let { "--th-size: ${it}px" },
            value("lineHeight")?.let { "--th-line: $it" },
            value("maxWidth")?.let { "--th-max-width: $it" },
            value("justify")?.let { "--th-align: ${if (it == "true") "justify" else "left"}" },
        )
        return if (declarations.isEmpty()) "" else ":root { ${declarations.joinToString("; ")}; }"
    }

    fun escape(text: String) = text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")

    /**
     * No hyphenation, automatic or soft (`&shy;`): in a paragraph with a
     * hyphenated line break, Chromium on Android puts the selection handles
     * in the wrong place, and dragging one jumps the selection to the end of
     * the paragraph (TXT-191).
     */
    internal val STYLESHEET = """
        @font-face { font-family: "Literata"; src: url("/assets/fonts/Literata.ttf") format("truetype"); font-weight: 200 900; font-style: normal; }
        @font-face { font-family: "Literata"; src: url("/assets/fonts/Literata-Italic.ttf") format("truetype"); font-weight: 200 900; font-style: italic; }
        @font-face { font-family: "Geist"; src: url("/assets/fonts/Geist.ttf") format("truetype"); font-weight: 100 900; }
        :root {
          --th-font: "Literata", Georgia, serif; --th-size: 19px; --th-line: 1.6; --th-max-width: 37em; --th-align: left;
          --th-bg: #ffffff; --th-fg: #111111; --th-muted: #666666; --th-link: #b7731c; --th-rule: #e5e5e5; --th-code-bg: #f5f5f5;
        }
        :root[data-theme="sepia"] { --th-bg: #f8f1e3; --th-fg: #3b3026; --th-muted: #74644f; --th-link: #9a5f22; --th-rule: #e6dcc8; --th-code-bg: #f1e9d8; }
        :root[data-theme="dark"] { color-scheme: dark; --th-bg: #161616; --th-fg: #f0f0f0; --th-muted: #9c9c9c; --th-link: #e0a657; --th-rule: #303030; --th-code-bg: #202020; }
        :root[data-theme="black"] { color-scheme: dark; --th-bg: #000000; --th-fg: #e6e6e6; --th-muted: #949494; --th-link: #e0a657; --th-rule: #222222; --th-code-bg: #0a0a0a; }
        :root[data-theme="dark"] .th-highlight, :root[data-theme="black"] .th-highlight {
          --th-highlight-yellow: rgba(255, 210, 60, 0.35); --th-highlight-green: rgba(120, 210, 120, 0.35);
          --th-highlight-blue: rgba(120, 170, 255, 0.35); --th-highlight-pink: rgba(255, 140, 190, 0.35); --th-highlight-purple: rgba(190, 150, 255, 0.35);
        }
        :root[data-theme="light"] .th-highlight, :root[data-theme="sepia"] .th-highlight {
          --th-highlight-yellow: rgba(255, 224, 102, 0.55); --th-highlight-green: rgba(140, 220, 140, 0.5);
          --th-highlight-blue: rgba(140, 190, 255, 0.5); --th-highlight-pink: rgba(255, 160, 200, 0.5); --th-highlight-purple: rgba(200, 160, 255, 0.5);
        }
        html { background: var(--th-bg); -webkit-text-size-adjust: 100%; }
        body { margin: 0; background: var(--th-bg); color: var(--th-fg); font-family: var(--th-font); font-size: var(--th-size); line-height: var(--th-line); overflow-wrap: break-word; -webkit-tap-highlight-color: transparent; }
        main { max-width: var(--th-max-width); margin: 0 auto; padding: 20px 22px 140px; }
        .th-header { margin-bottom: 1.6em; }
        .th-title { font-size: 1.55em; line-height: 1.2; margin: 0 0 0.45em; font-weight: 600; letter-spacing: -0.015em; }
        .th-byline { color: var(--th-muted); font-family: "Geist", sans-serif; font-size: 0.72em; margin: 0; }
        .th-video { position: relative; display: block; aspect-ratio: 16 / 9; margin: 0 0 1.6em; border-radius: 6px; overflow: hidden; background: var(--th-code-bg); transition: scale 150ms ease-out; }
        .th-video:active { scale: 0.98; }
        .th-video img { width: 100%; height: 100%; object-fit: cover; display: block; }
        .th-video::after { content: ""; position: absolute; inset: 0; border-radius: inherit; outline: 1px solid rgba(0, 0, 0, 0.1); outline-offset: -1px; pointer-events: none; }
        :root[data-theme="dark"] .th-video::after, :root[data-theme="black"] .th-video::after { outline-color: rgba(255, 255, 255, 0.1); }
        .th-video-play { position: absolute; top: 50%; left: 50%; translate: -50% -50%; display: grid; place-items: center; width: 64px; height: 64px; border-radius: 50%; background: rgba(0, 0, 0, 0.6); color: #ffffff; pointer-events: none; }
        .th-video-play svg { width: 28px; height: 28px; margin-left: 3px; }
        article { text-align: var(--th-align); hyphens: none; }
        article p, article ul, article ol, article blockquote, article pre, article figure, article table { margin: 0 0 1.1em; }
        article h1, article h2, article h3, article h4 { line-height: 1.25; margin: 1.6em 0 0.6em; font-weight: 650; text-align: left; }
        article h1 { font-size: 1.35em; } article h2 { font-size: 1.25em; } article h3 { font-size: 1.1em; } article h4 { font-size: 1em; }
        article a { color: var(--th-link); text-decoration: underline; text-decoration-color: color-mix(in srgb, var(--th-link) 40%, transparent); text-underline-offset: 0.15em; }
        article img, article video, article iframe { max-width: 100%; height: auto; border-radius: 6px; display: block; margin: 0 auto; }
        article figure { margin-left: 0; margin-right: 0; }
        article figcaption { font-size: 0.78em; color: var(--th-muted); margin-top: 0.5em; text-align: left; font-family: "Geist", sans-serif; }
        article blockquote { border-left: 3px solid var(--th-rule); margin-left: 0; padding-left: 1em; color: var(--th-muted); }
        article pre { background: var(--th-code-bg); padding: 0.9em 1em; border-radius: 8px; overflow-x: auto; font-size: 0.8em; line-height: 1.5; text-align: left; }
        article code { font-family: ui-monospace, monospace; font-size: 0.88em; background: var(--th-code-bg); padding: 0.1em 0.3em; border-radius: 4px; }
        article pre code { background: none; padding: 0; font-size: inherit; }
        article hr { border: 0; border-top: 1px solid var(--th-rule); margin: 2em 0; }
        article table { border-collapse: collapse; font-size: 0.85em; display: block; overflow-x: auto; }
        article td, article th { border: 1px solid var(--th-rule); padding: 0.4em 0.6em; text-align: left; }
        .th-footer { margin-top: 3em; padding-top: 1em; border-top: 1px solid var(--th-rule); font-size: 0.75em; font-family: "Geist", sans-serif; }
        .th-footer a { color: var(--th-muted); }
        ::selection { background: rgba(183, 115, 28, 0.25); }
        .th-highlight.is-active { outline-color: var(--th-fg); }
    """.trimIndent()

    /**
     * Served as `/bridge/bridge.js`. Imports the shared module and exposes
     * `window.texthyper` for native calls; posts JSON messages back through
     * the `texthyperNative` web message listener.
     */
    val BRIDGE_JS = """
        import { Reader } from "/assets/reader/reader.js";

        const post = (type, payload = {}) => window.texthyperNative?.postMessage(JSON.stringify({ type, ...payload }));
        const root = document.getElementById("article");
        const reader = new Reader(root, {
          contentVersion: window.TEXTHYPER_CONTENT_VERSION || null,
          onHighlightTap(id, { event }) {
            event.preventDefault();
            post("highlightTapped", { id: String(id) });
          }
        });
        window.texthyperReader = reader;

        function applySettings(s) {
          const style = document.documentElement.style;
          if (s.fontFamily) style.setProperty("--th-font", s.fontFamily);
          if (s.fontSize) style.setProperty("--th-size", s.fontSize + "px");
          if (s.lineHeight) style.setProperty("--th-line", String(s.lineHeight));
          if (s.maxWidth) style.setProperty("--th-max-width", s.maxWidth);
          style.setProperty("--th-align", s.justify ? "justify" : "left");
          if (s.theme) document.documentElement.dataset.theme = s.theme;
        }
        applySettings(window.TEXTHYPER_SETTINGS || {});

        function scrollMetrics() {
          const max = document.documentElement.scrollHeight - window.innerHeight;
          const fraction = max > 0 ? Math.min(1, Math.max(0, window.scrollY / max)) : 1;
          return { fraction, position: reader.visiblePosition(0) };
        }

        let progressTimer = null;
        window.addEventListener("scroll", () => {
          if (progressTimer) return;
          progressTimer = setTimeout(() => {
            progressTimer = null;
            post("progress", scrollMetrics());
          }, 400);
        }, { passive: true });

        window.texthyper = {
          applySettings,
          paintAll(highlights) {
            const results = reader.paintAll(highlights);
            return Object.fromEntries(Array.from(results, ([id, r]) => [id, r]));
          },
          paint(highlight) { return reader.paint(highlight); },
          remove(id) { reader.remove(id); },
          currentSelection() {
            const selection = document.getSelection();
            if (!selection || selection.isCollapsed) return null;
            return reader.describeSelection(selection);
          },
          clearSelection() { document.getSelection()?.removeAllRanges(); },
          setActive(id) {
            for (const mark of root.querySelectorAll(".th-highlight.is-active")) mark.classList.remove("is-active");
            if (id != null) for (const mark of reader.marks(id)) mark.classList.add("is-active");
          },
          scrollToHighlight(id) { reader.scrollTo(id); },
          scrollToPosition(position) { return reader.scrollToPosition(position); },
          scrollToFraction(fraction) {
            const max = document.documentElement.scrollHeight - window.innerHeight;
            window.scrollTo({ top: Math.max(0, max * fraction) });
          },
          metrics: scrollMetrics
        };

        // Every tap acts at once; a second quick one on the same paragraph
        // highlights it whole (reader.doubleTap). A tap on a highlight or a
        // link doesn't start one.
        document.addEventListener("click", (event) => {
          const onHighlight = event.target?.closest?.(".th-highlight");
          const link = event.target?.closest?.("a[href]");
          if (link && !onHighlight) {
            event.preventDefault();
            // A footnote, or any link to a place in this article, goes there;
            // the address it resolves to is the page's own and opens nothing.
            const anchor = link.getAttribute("href");
            if (anchor.startsWith("#")) {
              // The id may be written with escapes.
              const id = anchor.slice(1);
              let decoded = id;
              try { decoded = decodeURIComponent(id); } catch {}
              (document.getElementById(decoded) ?? document.getElementById(id))?.scrollIntoView({ block: "center", behavior: "smooth" });
            } else {
              post("openLink", { url: link.href });
            }
          }
          const paragraph = reader.doubleTap(onHighlight || link ? {} : event);
          if (paragraph) post("paragraphDoubleTapped", paragraph);
        });

        post("ready");
    """.trimIndent()
}
