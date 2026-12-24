import Foundation
import TexthyperKit

/// Builds the HTML document the reader shows: our chrome and stylesheet around
/// the article's `content_html`, plus the shared `reader/` module and a small
/// bridge to native code. Everything loads from the `texthyper://local/`
/// origin served by `ReaderSchemeHandler`.
enum ReaderPage {
    static let origin = URL(string: "texthyper://local/")!

    static func baseURL(articleID: String) -> URL {
        origin.appending(path: "articles/\(articleID)/")
    }

    /// What shows above the article: nothing, key points still being made,
    /// or the key points.
    enum KeyPointsBlock {
        case none
        case pending
        case ready(KeyPoints)
    }

    static func html(for article: Article, contentHTML: String, storage: ArticleStorage, settings: [String: Any], keyPoints: KeyPointsBlock = .none) -> String {
        let manifest = storage.imageManifest(articleID: article.id)
        let body = rewriteImages(in: contentHTML, manifest: manifest)
        let settingsJSON = (try? JSONSerialization.data(withJSONObject: settings)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        let versionJSON = jsonString(article.contentVersion ?? "")
        // The bridge applies the settings once it runs, but that is after the
        // first paint; the theme goes on the root tag too so the page never
        // shows light for a frame before turning dark.
        let theme = (settings["theme"] as? String).map { " data-theme=\"\(escape($0))\"" } ?? ""
        // Two pages from the first paint too, or the article shows as one
        // column for a moment.
        let layout = settings["spread"] as? Bool == true ? " data-layout=\"spread\"" : ""
        let initialStyle = initialStyle(settings)

        var byline: [String] = []
        if let author = article.author, !author.isEmpty {
            byline.append("By \(escape(author))")
        }
        byline.append(escape(article.domain))
        if let date = article.publishedAt {
            byline.append(escape(date.formatted(date: .long, time: .omitted)))
        }

        return """
        <!DOCTYPE html>
        <html lang="en"\(theme)\(layout)>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover, user-scalable=no">
        <link rel="stylesheet" href="/reader/reader.css">
        <style>\(stylesheet)</style>
        <style>\(initialStyle)</style>
        </head>
        <body>
        <main>
        <header class="th-header">
          <h1 class="th-title">\(escape(article.title))</h1>
          <p class="th-byline">\(byline.joined(separator: " · "))</p>
        </header>
        \(videoSection(for: article, manifest: manifest))
        \(keyPointsSection(keyPoints))
        <article id="article">\(body)</article>
        <footer class="th-footer">
          <a href="\(escape(article.url))">View original</a>
        </footer>
        </main>
        <script>
        window.TEXTHYPER_SETTINGS = \(settingsJSON);
        window.TEXTHYPER_CONTENT_VERSION = \(versionJSON);
        </script>
        <script type="module" src="/reader/bridge.js"></script>
        </body>
        </html>
        """
    }

    /// A saved YouTube video: its thumbnail with a play button, a link the
    /// reader opens in YouTube. Outside `#article`, like the key points, so
    /// highlights still anchor to the description alone.
    static func videoSection(for article: Article, manifest: [String: String]) -> String {
        guard let video = YouTubeVideo(url: article.url) else { return "" }
        let thumbnail = video.thumbnailURL(leadImage: article.thumbnailURL).absoluteString
        let src = manifest[thumbnail].map { "images/\($0)" } ?? thumbnail
        return """
        <a class="th-video" href="\(escape(video.watchURL.absoluteString))" aria-label="Play on YouTube">\
        <img src="\(escape(src))" alt="" onerror="this.onerror = null; this.src = '\(escape(video.youTubeThumbnailURL.absoluteString))'">\
        <span class="th-video-play" aria-hidden="true"><svg viewBox="0 0 24 24"><path d="M8 5.14v13.72a1 1 0 0 0 1.5.86l11.24-6.86a1 1 0 0 0 0-1.72L9.5 4.28A1 1 0 0 0 8 5.14z"/></svg></span>\
        </a>
        """
    }

    /// Outside `#article`, so it is no part of the text highlights anchor to.
    static func keyPointsSection(_ block: KeyPointsBlock) -> String {
        switch block {
        case .none: ""
        case .pending: "<section id=\"th-keypoints\" class=\"th-keypoints\">\(keyPointsInner(nil))</section>"
        case let .ready(points): "<section id=\"th-keypoints\" class=\"th-keypoints\">\(keyPointsInner(points))</section>"
        }
    }

    /// The block's contents: a heading, the points (or placeholder lines
    /// while they are made) and the way to ask about the article.
    static func keyPointsInner(_ points: KeyPoints?) -> String {
        let list = if let points {
            "<ul>" + points.points.map { "<li>\(escape($0))</li>" }.joined() + "</ul>"
        } else {
            "<ul class=\"th-keypoints-pending\" aria-label=\"Making key points\"><li></li><li></li><li></li></ul>"
        }
        let note = points?.partial == true ? "<p class=\"th-keypoints-note\">From the opening of the article.</p>" : ""
        return "<h2>Key points</h2>\(list)\(note)<a class=\"th-keypoints-ask\" href=\"\(askURL.absoluteString)\">Ask about this article</a>"
    }

    /// The key points block's link to the question box, caught by the reader.
    static let askURL = URL(string: "texthyper://local/ask")!

    /// The typography settings as root variables, mirroring `applySettings` in
    /// the bridge, so the first paint already has the right size and face and
    /// the text doesn't reflow when the bridge runs.
    static func initialStyle(_ settings: [String: Any]) -> String {
        var declarations: [String] = []
        if let font = settings["fontFamily"] as? String {
            declarations.append("--th-font: \(cssSafe(font))")
        }
        if let size = settings["fontSize"] as? Double {
            declarations.append("--th-size: \(size)px")
        }
        if let line = settings["lineHeight"] as? Double {
            declarations.append("--th-line: \(line)")
        }
        if let width = settings["maxWidth"] as? String {
            declarations.append("--th-max-width: \(cssSafe(width))")
        }
        if let justify = settings["justify"] as? Bool {
            declarations.append("--th-align: \(justify ? "justify" : "left")")
        }
        return declarations.isEmpty ? "" : ":root { \(declarations.joined(separator: "; ")); }"
    }

    /// Values come from our own fixed lists; this only keeps a stray brace or
    /// tag from breaking out of the style block.
    private static func cssSafe(_ value: String) -> String {
        value.filter { !"{}<>;".contains($0) }
    }

    /// Points `<img src>` at the offline copies we have; others keep their remote URL.
    static func rewriteImages(in html: String, manifest: [String: String]) -> String {
        guard !manifest.isEmpty else { return html }
        var result = html
        for (remote, file) in manifest {
            result = result.replacingOccurrences(of: "src=\"\(remote)\"", with: "src=\"images/\(file)\"")
            result = result.replacingOccurrences(of: "src='\(remote)'", with: "src='images/\(file)'")
        }
        return result
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func jsonString(_ text: String) -> String {
        (try? JSONSerialization.data(withJSONObject: [text])).map { data in
            var s = String(decoding: data, as: UTF8.self)
            s.removeFirst()
            s.removeLast()
            return s
        } ?? "\"\""
    }

    // MARK: Stylesheet

    static let stylesheet = """
    @font-face { font-family: Literata; src: url(/fonts/Literata.ttf); font-weight: 200 900; }
    @font-face { font-family: Literata; src: url(/fonts/Literata-Italic.ttf); font-weight: 200 900; font-style: italic; }
    /* The web app's themes (app/assets/tailwind/application.css). */
    :root {
      --th-font: Literata, Georgia, serif;
      --th-size: 18px;
      --th-line: 1.55;
      --th-max-width: 36em;
      --th-align: left;
      --th-bg: #ffffff;
      --th-fg: #111111;
      --th-muted: #666666;
      --th-link: #b7731c;
      --th-rule: #e5e5e5;
      --th-code-bg: rgba(0, 0, 0, 0.05);
    }
    :root[data-theme="sepia"] {
      --th-bg: #f8f1e3; --th-fg: #3b3026; --th-muted: #74644f; --th-link: #9a5f22; --th-rule: #e6dcc8; --th-code-bg: rgba(74, 63, 47, 0.08);
    }
    :root[data-theme="dark"] {
      color-scheme: dark;
      --th-bg: #161616; --th-fg: #f0f0f0; --th-muted: #9c9c9c; --th-link: #e0a657; --th-rule: #303030; --th-code-bg: rgba(255, 255, 255, 0.08);
    }
    :root[data-theme="black"] {
      color-scheme: dark;
      --th-bg: #000000; --th-fg: #e6e6e6; --th-muted: #949494; --th-link: #e0a657; --th-rule: #222222; --th-code-bg: rgba(255, 255, 255, 0.08);
    }
    :root[data-theme="dark"] .th-highlight, :root[data-theme="black"] .th-highlight {
      --th-highlight-yellow: rgba(255, 210, 60, 0.35);
      --th-highlight-green: rgba(120, 210, 120, 0.35);
      --th-highlight-blue: rgba(120, 170, 255, 0.35);
      --th-highlight-pink: rgba(255, 140, 190, 0.35);
      --th-highlight-purple: rgba(190, 150, 255, 0.35);
    }
    html { background: var(--th-bg); -webkit-text-size-adjust: 100%; }
    body {
      margin: 0; padding: 0;
      background: var(--th-bg); color: var(--th-fg);
      font-family: var(--th-font); font-size: var(--th-size); line-height: var(--th-line);
      -webkit-font-smoothing: antialiased;
      overflow-wrap: break-word;
    }
    main {
      max-width: var(--th-max-width);
      margin: 0 auto;
      /* Top and bottom bars are scroll-view content insets; only the sides need the safe area. */
      padding: 16px max(20px, env(safe-area-inset-right)) 120px max(20px, env(safe-area-inset-left));
    }
    .th-header { margin-bottom: 1.6em; }
    .th-title { font-size: 1.55em; line-height: 1.2; margin: 0 0 0.4em; font-weight: 600; letter-spacing: -0.015em; }
    .th-byline { color: var(--th-muted); font-size: 0.8em; margin: 0; }
    article { text-align: var(--th-align); hyphens: auto; -webkit-hyphens: auto; }
    article p, article ul, article ol, article blockquote, article pre, article figure, article table { margin: 0 0 1.1em; }
    article h1, article h2, article h3, article h4 { line-height: 1.25; margin: 1.6em 0 0.6em; font-weight: 700; text-align: left; }
    article h1 { font-size: 1.35em; } article h2 { font-size: 1.25em; } article h3 { font-size: 1.1em; } article h4 { font-size: 1em; }
    article a { color: var(--th-link); text-decoration: underline; text-decoration-color: color-mix(in srgb, var(--th-link) 40%, transparent); text-underline-offset: 0.15em; }
    article img, article video, article iframe { max-width: 100%; height: auto; border-radius: 6px; display: block; margin: 0 auto; }
    article figure { margin-left: 0; margin-right: 0; }
    article figcaption { font-size: 0.8em; color: var(--th-muted); margin-top: 0.5em; text-align: left; }
    article blockquote { border-left: 3px solid var(--th-rule); margin-left: 0; padding-left: 1em; color: var(--th-muted); }
    article pre { background: var(--th-code-bg); padding: 0.9em 1em; border-radius: 8px; overflow-x: auto; font-size: 0.8em; line-height: 1.5; text-align: left; -webkit-hyphens: none; hyphens: none; }
    article code { font-family: ui-monospace, Menlo, monospace; font-size: 0.9em; background: var(--th-code-bg); padding: 0.1em 0.3em; border-radius: 4px; }
    article pre code { background: none; padding: 0; font-size: inherit; }
    article hr { border: 0; border-top: 1px solid var(--th-rule); margin: 2em 0; }
    article table { border-collapse: collapse; font-size: 0.85em; display: block; overflow-x: auto; }
    article td, article th { border: 1px solid var(--th-rule); padding: 0.4em 0.6em; text-align: left; }
    .th-keypoints {
      margin: 0 0 2em; padding: 0.9em 1.1em 1em; border-radius: 12px;
      background: var(--th-code-bg); font-size: 0.82em; line-height: 1.45;
      -webkit-user-select: none; user-select: none; break-inside: avoid;
    }
    .th-keypoints h2 { font-size: 0.78em; letter-spacing: 0.06em; text-transform: uppercase; color: var(--th-muted); margin: 0 0 0.6em; font-weight: 600; }
    .th-keypoints ul { margin: 0 0 0.8em; padding-left: 1.15em; }
    .th-keypoints li { margin: 0 0 0.4em; }
    .th-keypoints-pending li { list-style: none; height: 0.9em; margin: 0 0 0.75em -1.15em; border-radius: 4px; background: var(--th-rule); animation: th-pulse 1.4s ease-in-out infinite; }
    .th-keypoints-pending li:nth-child(2) { width: 88%; animation-delay: 0.15s; }
    .th-keypoints-pending li:nth-child(3) { width: 64%; animation-delay: 0.3s; }
    @keyframes th-pulse { 50% { opacity: 0.45; } }
    @media (prefers-reduced-motion: reduce) { .th-keypoints-pending li { animation: none; } }
    .th-keypoints-note { color: var(--th-muted); margin: -0.4em 0 0.8em; font-size: 0.9em; }
    .th-keypoints-ask { color: var(--th-link); font-weight: 600; text-decoration: none; }
    .th-video {
      position: relative; display: block; aspect-ratio: 16 / 9; margin: 0 0 1.6em;
      border-radius: 6px; overflow: hidden; background: var(--th-code-bg);
      -webkit-user-select: none; user-select: none; -webkit-touch-callout: none;
      -webkit-tap-highlight-color: transparent; break-inside: avoid;
    }
    .th-video img { width: 100%; height: 100%; object-fit: cover; display: block; }
    .th-video-play {
      position: absolute; top: 50%; left: 50%; width: 64px; height: 64px; margin: -32px 0 0 -32px;
      display: grid; place-items: center; border-radius: 50%;
      background: rgba(0, 0, 0, 0.6); color: #fff;
      box-shadow: 0 2px 12px rgba(0, 0, 0, 0.25);
      transition: transform 0.15s ease-out, background-color 0.15s ease-out;
    }
    .th-video-play svg { width: 30px; height: 30px; fill: currentColor; margin-left: 3px; }
    .th-video:active .th-video-play { transform: scale(0.94); background: rgba(0, 0, 0, 0.72); }
    .th-footer { margin-top: 3em; padding-top: 1em; border-top: 1px solid var(--th-rule); font-size: 0.8em; }
    .th-footer a { color: var(--th-muted); }
    /* The tapped highlight: a deeper shade, not an outline, which would box
       every piece of a highlight that runs through a link or italics. */
    .th-highlight.is-active { outline: none; background-image: linear-gradient(rgba(127, 127, 127, 0.28), rgba(127, 127, 127, 0.28)); }

    /* Two pages side by side, like an open book (iPhone Duo open, iPad in
       landscape). The text flows through columns that run off to the right;
       body is the window onto one pair of them, and turning the page slides
       main along by that window's width. Native code says where the window
       sits (centred on the fold) and how far the bars reach in. */
    :root[data-layout="spread"] { height: 100%; overflow: clip; }
    :root[data-layout="spread"] body {
      position: absolute; top: 0; bottom: 0;
      left: var(--th-spread-left, 0px); width: var(--th-spread-width, 100vw);
      overflow: clip;
    }
    :root[data-layout="spread"] main {
      --th-page-margin: 36px;
      box-sizing: border-box; width: 100%; height: 100%; max-width: none; margin: 0;
      padding: calc(var(--th-inset-top, 0px) + 34px) var(--th-page-margin) calc(var(--th-inset-bottom, 0px) + 34px);
      column-count: 2; column-gap: calc(var(--th-page-margin) * 2); column-fill: auto;
      transform: translateX(var(--th-page-offset, 0px));
    }
    /* Shown once it is on the right page, not on page one first. */
    :root[data-layout="spread"]:not([data-shown]) main { visibility: hidden; }
    :root[data-layout="spread"] article p { orphans: 2; widows: 2; }
    /* A heading never ends a page: its box, which can't be split, reaches down
       over the first lines of what follows (WebKit ignores break-after here). */
    :root[data-layout="spread"] article :is(h1, h2, h3, h4) { break-inside: avoid; padding-bottom: 3.4em; margin-bottom: -2.8em; }
    :root[data-layout="spread"] :is(article figure, article img, article video, article iframe, article pre, article table, article [data-formula], .th-footer) { break-inside: avoid; }
    :root[data-layout="spread"] article :is(img, video) {
      width: auto; object-fit: contain;
      max-height: calc(100vh - var(--th-inset-top, 0px) - var(--th-inset-bottom, 0px) - 120px);
    }
    """

    // MARK: Bridge

    /// Served as `/reader/bridge.js`. Imports the shared module and exposes
    /// `window.texthyper` for native calls; posts messages back through
    /// `webkit.messageHandlers.texthyper`.
    static let bridgeJS = """
    import { Reader, snapToWords, selectorsFor } from "/reader/reader.js";

    const post = (type, payload = {}) => window.webkit?.messageHandlers?.texthyper?.postMessage({ type, ...payload });
    const root = document.getElementById("article");
    const reader = new Reader(root, {
      contentVersion: window.TEXTHYPER_CONTENT_VERSION || null,
      onHighlightTap(id, { event }) {
        event.preventDefault();
        post("highlightTapped", { id, rect: reader.boundingRect(id) });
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
      // On the root, not body: the canvas WebKit shows behind not-yet-rendered
      // tiles while scrolling takes its colour from html's background.
      if (s.theme) document.documentElement.dataset.theme = s.theme;
    }
    applySettings(window.TEXTHYPER_SETTINGS || {});

    // --- Two pages ---------------------------------------------------------
    // While the layout is two pages: which pair is showing, how many there
    // are, and the first character on the left page. That character is what
    // stays put when the pages are laid out again (another text size, a
    // rotation, a picture arriving).
    const main = document.querySelector("main");
    const footer = document.querySelector(".th-footer");
    const rootStyle = document.documentElement.style;
    let spread = document.documentElement.dataset.layout === "spread" ? { page: 0, pages: 1, anchor: null } : null;
    let settleTimer = null;

    // Which pair a point on screen belongs to: pairs sit a step apart to the
    // right of main's own left edge, wherever main has been slid to.
    const step = () => document.body.getBoundingClientRect().width;
    const pageAt = (x) => Math.max(0, Math.floor((x - main.getBoundingClientRect().left) / step()));
    function pageOf(position) {
      const range = reader.rangeFor({ start: position, end: position + 1 });
      const rect = range?.getClientRects()[0];
      return rect ? pageAt(rect.left + 1) : null;
    }
    // The first character of the article on the left page, if text starts there.
    function spreadStart() {
      const box = document.body.getBoundingClientRect();
      const style = getComputedStyle(main);
      const top = parseFloat(style.paddingTop);
      const bottom = box.height - parseFloat(style.paddingBottom);
      // Down the left page, then the right: a page may be all picture.
      for (const x of [box.left + parseFloat(style.paddingLeft) + 4, box.left + box.width / 2 + parseFloat(style.paddingLeft) + 4]) {
        for (let y = top + 4; y < bottom; y += 14) {
          const at = caretAt(x, y);
          if (at !== null) return at;
        }
      }
      return null;
    }
    function showPage(page, { animate = false, keepAnchor = false } = {}) {
      const was = spread.page;
      spread.page = Math.min(spread.pages - 1, Math.max(0, page));
      main.style.transition = animate ? "transform 0.32s cubic-bezier(0.22, 0.8, 0.24, 1)" : "none";
      rootStyle.setProperty("--th-page-offset", -(spread.page * step()) + "px");
      // Laid out again on the same pages: nothing moved for the reader.
      if (keepAnchor && spread.page === was) {
        post("page", { page: spread.page, pages: spread.pages });
        return;
      }
      if (!scrolling) {
        scrolling = true;
        post("scrollStart");
      }
      clearTimeout(settleTimer);
      settleTimer = setTimeout(() => {
        scrolling = false;
        if (!spread) return;
        if (!keepAnchor) spread.anchor = spread.page === 0 ? 0 : spreadStart() ?? spread.anchor;
        post("scrollEnd");
        post("page", { page: spread.page, pages: spread.pages });
        post("progress", scrollMetrics());
      }, animate ? 340 : 0);
    }
    // Counts the pages again and goes back to the one with the anchor.
    function layOutSpread() {
      if (!spread) return;
      spread.pages = pageAt(footer.getBoundingClientRect().right - 1) + 1;
      const page = spread.anchor === null ? null : pageOf(spread.anchor);
      showPage(page ?? spread.page, { keepAnchor: true });
      post("laidOut");
    }
    function show() { document.documentElement.dataset.shown = "true"; }
    // Asks native code to turn the page, which it does with or without the
    // page-turn animation (turnPage below is the plain slide, or the jump
    // once the paper page has landed).
    function requestTurn(delta) { if (spread) post("turn", { delta }); }
    window.addEventListener("resize", layOutSpread);
    // A font that arrives late sets the text again, into more or fewer pages.
    document.fonts.addEventListener("loadingdone", layOutSpread);
    document.addEventListener("load", (event) => { if (event.target?.tagName === "IMG") layOutSpread(); }, true);
    window.addEventListener("keydown", (event) => {
      if (!spread) return;
      if (["ArrowRight", "PageDown", " "].includes(event.key)) requestTurn(1);
      else if (["ArrowLeft", "PageUp"].includes(event.key)) requestTurn(-1);
      else return;
      event.preventDefault();
    });
    // A trackpad or mouse wheel: one page per gesture.
    let wheeled = 0, wheelRest = null;
    window.addEventListener("wheel", (event) => {
      if (!spread) return;
      clearTimeout(wheelRest);
      wheelRest = setTimeout(() => { wheeled = 0; }, 180);
      if (wheeled === null) return;
      wheeled += Math.abs(event.deltaX) > Math.abs(event.deltaY) ? event.deltaX : event.deltaY;
      if (Math.abs(wheeled) < 60) return;
      requestTurn(Math.sign(wheeled));
      wheeled = null;
    }, { passive: true });

    function scrollMetrics() {
      if (spread) {
        return { fraction: spread.pages > 1 ? spread.page / (spread.pages - 1) : 1, position: spread.anchor };
      }
      const max = document.documentElement.scrollHeight - window.innerHeight;
      const fraction = max > 0 ? Math.min(1, Math.max(0, window.scrollY / max)) : 1;
      return { fraction, position: reader.visiblePosition(topInset) };
    }

    let topInset = 0;
    let progressTimer = null;
    // Besides the reading position, native code hears when a scroll starts
    // and stops (to move what floats over the text out of the way) and which
    // way a deliberate scroll goes (to hide and show the bars).
    let scrolling = false;
    let scrollIdleTimer = null;
    let lastY = window.scrollY;
    let travelled = 0;
    let announced = false;
    let atEdge = true;
    // Only a scroll that starts under a finger says where the reader is
    // heading; restoring the position, rotating or changing the text size
    // move the page too. Each drag is judged on its own.
    let fromTouch = false;
    document.addEventListener("touchstart", () => {
      fromTouch = true;
      travelled = 0;
      announced = false;
    }, { passive: true });
    window.addEventListener("scroll", () => {
      if (!scrolling) {
        scrolling = true;
        post("scrollStart");
      }
      clearTimeout(scrollIdleTimer);
      scrollIdleTimer = setTimeout(() => {
        scrolling = false;
        fromTouch = false;
        post("scrollEnd");
      }, 160);

      const max = document.documentElement.scrollHeight - window.innerHeight;
      const y = Math.min(max, Math.max(0, window.scrollY));
      const delta = y - lastY;
      lastY = y;
      // One message per run in a direction, once it has gone far enough to
      // be meant; the top and the end of the article count as scrolling up.
      if (delta !== 0 && Math.sign(delta) !== Math.sign(travelled)) {
        travelled = 0;
        announced = false;
      }
      travelled += delta;
      const edge = y <= 0 || y >= max - 40;
      if (!fromTouch) {
        // not the reader's doing
      } else if (edge && !atEdge) {
        post("scrollDirection", { direction: "up" });
      } else if (!edge && !announced && Math.abs(travelled) > 40) {
        announced = true;
        post("scrollDirection", { direction: travelled > 0 ? "down" : "up" });
      }
      atEdge = edge;

      if (progressTimer) return;
      progressTimer = setTimeout(() => {
        progressTimer = null;
        post("progress", scrollMetrics());
      }, 400);
    }, { passive: true });

    // Sliding a finger along the text highlights it as it goes. The passage
    // is painted under a temporary id until native code stores it.
    const SLIDE_ID = "th-slide";
    let slide = null;
    // Where the finger came down, in the page's own coordinates. Native code
    // reports points in the web view's, which sit lower by the top inset.
    let touchOrigin = null;
    function caretAt(x, y) {
      const range = document.caretRangeFromPoint(x, y);
      if (!range || range.startContainer.nodeType !== Node.TEXT_NODE || !root.contains(range.startContainer)) return null;
      return reader.index.indexOf(range.startContainer, range.startOffset);
    }
    // Whether a slide may start under this finger: on the article's text,
    // and not in a block that scrolls sideways itself.
    document.addEventListener("touchstart", (event) => {
      const touch = event.touches[0];
      touchOrigin = { x: touch.clientX, y: touch.clientY };
      const formula = event.target?.closest?.("[data-formula]");
      const sideways = Boolean(event.target?.closest?.("pre, table")) || Boolean(formula && formula.scrollWidth > formula.clientWidth);
      const slidable = event.touches.length === 1 && !sideways && caretAt(touch.clientX, touch.clientY) !== null;
      post("touchStart", { slidable, sideways });
    }, { passive: true });

    window.texthyper = {
      slideTo(fromX, fromY, x, y, color) {
        if (!touchOrigin) return;
        if (!slide) {
          const anchor = caretAt(touchOrigin.x, touchOrigin.y);
          if (anchor === null) return;
          slide = { anchor, start: null, end: null };
        }
        const focus = caretAt(touchOrigin.x + x - fromX, touchOrigin.y + y - fromY);
        if (focus === null) return;
        const text = reader.text;
        let start = Math.min(slide.anchor, focus);
        let end = Math.max(slide.anchor, focus);
        while (start < text.length && text[start] === " ") start++;
        end = Math.max(end, start + 1);
        [start, end] = snapToWords(text, start, end);
        if (start === slide.start && end === slide.end) return;
        slide.start = start;
        slide.end = end;
        reader.paint({ id: SLIDE_ID, ...selectorsFor(text, start, end), content_version: reader.contentVersion || "slide", color });
      },
      // The passage the slide covered, as selectors. Its paint stays until
      // the stored highlight is painted over it (remove(SLIDE_ID)).
      endSlide() {
        const ended = slide;
        slide = null;
        if (!ended || ended.start === null) return null;
        return selectorsFor(reader.text, ended.start, ended.end);
      },
      cancelSlide() {
        slide = null;
        reader.remove(SLIDE_ID);
      },
      applySettings(s) {
        applySettings(s);
        layOutSpread();
      },
      setTopInset(px) { topInset = px; },
      // One scrolling column (null) or two pages, in the box and with the
      // insets given. The reader stays at the passage they were on.
      setLayout(layout) {
        const position = spread ? spread.anchor : reader.visiblePosition(topInset);
        if (layout) {
          rootStyle.setProperty("--th-spread-left", layout.left + "px");
          rootStyle.setProperty("--th-spread-width", layout.width + "px");
          rootStyle.setProperty("--th-inset-top", layout.top + "px");
          rootStyle.setProperty("--th-inset-bottom", layout.bottom + "px");
          if (!spread) {
            spread = { page: 0, pages: 1, anchor: position };
            document.documentElement.dataset.layout = "spread";
            window.scrollTo(0, 0);
            show();
          }
          layOutSpread();
        } else if (spread) {
          spread = null;
          clearTimeout(settleTimer);
          scrolling = false;
          delete document.documentElement.dataset.layout;
          rootStyle.removeProperty("--th-page-offset");
          main.style.transition = "";
          if (position) reader.scrollToPosition(position);
          post("scrollEnd");
        }
      },
      // The plain page turn: the next pair slides in.
      turnPage(delta, animate) {
        if (!spread) return null;
        const page = spread.page + delta;
        if (page < 0 || page >= spread.pages) return null;
        showPage(page, { animate });
        return page;
      },
      // Shows another pair for a picture to be taken of it, without going
      // there; null is back to the pair the reader is on.
      // Whether the last turn is over and the reading position noted.
      settled() { return !scrolling; },
      peek(page) {
        if (!spread) return;
        main.style.transition = "none";
        rootStyle.setProperty("--th-page-offset", -((page ?? spread.page) * step()) + "px");
      },
      show,
      paintAll(highlights) {
        const results = reader.paintAll(highlights);
        return Object.fromEntries(Array.from(results, ([id, r]) => [id, r]));
      },
      paint(highlight) { return reader.paint(highlight); },
      remove(id) { reader.remove(id); },
      // What a double tap where the last finger came down lands on: a
      // highlight ({ highlight, rect }), a whole paragraph (selectors), or
      // null (a link, a heading, a page's edge in two pages).
      doubleTapTarget() {
        if (!touchOrigin) return null;
        const element = document.elementFromPoint(touchOrigin.x, touchOrigin.y);
        const mark = element?.closest?.(".th-highlight");
        if (mark) {
          const id = mark.dataset.highlightId;
          return { highlight: id, rect: reader.boundingRect(id) };
        }
        if (!element || element.closest("a[href]")) return null;
        if (spread) {
          const box = document.body.getBoundingClientRect();
          const x = (touchOrigin.x - box.left) / box.width;
          if (x < 0.25 || x > 0.75) return null;
        }
        return reader.describeParagraph(element);
      },
      // The selection as a highlight would cover it (whole words, see
      // snapToWords), and where it is on screen.
      currentSelection() {
        const selection = document.getSelection();
        if (!selection || selection.isCollapsed) return null;
        const selectors = reader.describeSelection(selection, { snap: true });
        if (!selectors) return null;
        const r = selection.getRangeAt(0).getBoundingClientRect();
        return { ...selectors, rect: { left: r.left, top: r.top, width: r.width, height: r.height } };
      },
      clearSelection() { document.getSelection()?.removeAllRanges(); },
      setActive(id) {
        for (const mark of root.querySelectorAll(".th-highlight.is-active")) mark.classList.remove("is-active");
        if (id != null) for (const mark of reader.marks(id)) mark.classList.add("is-active");
      },
      highlightRect(id) { return reader.boundingRect(id); },
      scrollToHighlight(id, instant) {
        const mark = reader.marks(id)[0];
        if (!mark) return false;
        if (!spread) reader.scrollTo(id, { block: "center", behavior: instant ? "instant" : "smooth" });
        else showPage(pageAt(mark.getClientRects()[0].left + 1));
        return true;
      },
      scrollToPosition(position) {
        if (!spread) return reader.scrollToPosition(position);
        if (pageOf(position) === null) return false;
        spread.anchor = position;
        layOutSpread();
        show();
        return true;
      },
      scrollToFraction(fraction) {
        if (spread) {
          showPage(Math.round(fraction * (spread.pages - 1)));
          show();
          return;
        }
        const max = document.documentElement.scrollHeight - window.innerHeight;
        window.scrollTo({ top: Math.max(0, max * fraction) });
      },
      metrics: scrollMetrics,
      // Key points arrived, or can't be made (null takes the block away).
      // It sits above the text, so a reader already below it keeps their place.
      setKeyPoints(html) {
        const section = document.getElementById("th-keypoints");
        if (!section) return;
        const before = section.offsetHeight;
        const above = !spread && section.getBoundingClientRect().bottom < 0;
        if (html === null) section.remove();
        else section.innerHTML = html;
        const after = html === null ? 0 : section.offsetHeight;
        if (above) window.scrollBy(0, after - before);
        layOutSpread();
      }
    };

    document.addEventListener("selectionchange", () => {
      const selection = document.getSelection();
      post("selectionChanged", { hasSelection: Boolean(selection && !selection.isCollapsed && root.contains(selection.anchorNode)) });
    });

    // The element a "#…" link points at; the id may be written with escapes.
    function inPageTarget(anchor) {
      const id = anchor.slice(1);
      let decoded = id;
      try { decoded = decodeURIComponent(id); } catch {}
      return document.getElementById(decoded) ?? document.getElementById(id);
    }

    document.addEventListener("click", (event) => {
      if (event.target?.closest?.(".th-highlight")) return;
      const link = event.target?.closest?.("a[href]");
      if (link) {
        event.preventDefault();
        // A footnote, or any link to a place in this article, goes there;
        // the address it resolves to is the page's own and opens nothing.
        const anchor = link.getAttribute("href");
        if (anchor.startsWith("#")) {
          const target = inPageTarget(anchor);
          // An empty anchor has no box of its own; its parent is on the same page.
          const rect = target?.getClientRects()[0] ?? target?.parentElement?.getClientRects()[0];
          if (!spread) target?.scrollIntoView({ block: "center", behavior: "smooth" });
          else if (rect) showPage(pageAt(rect.left + 1));
        } else {
          post("openLink", { url: link.href });
        }
      } else if (spread) {
        // The outer part of either page turns it; the middle is a plain tap.
        const box = document.body.getBoundingClientRect();
        const x = (event.clientX - box.left) / box.width;
        if (x < 0.25) requestTurn(-1);
        else if (x > 0.75) requestTurn(1);
        else post("tap");
      } else {
        post("tap");
      }
    });

    // The font first: the text reflows when it arrives, and native code
    // restores the reading position and places highlights once ready.
    await Promise.race([
      Promise.all(["", "italic "].map((style) => document.fonts.load(`${style}16px Literata`))),
      new Promise((resolve) => setTimeout(resolve, 500))
    ]).catch(() => {});
    layOutSpread();
    // Native code shows the pages once the reading position is back; this is
    // for when it has nothing to restore.
    setTimeout(show, 600);
    post("ready");
    """
}
