# reader/

The one implementation of highlight anchoring, shared by the web reader and
the iOS and Android apps. Plain ES module, no dependencies, no build step:

- `reader.js`: the module. Import it through importmap on the web (`import { Reader } from "reader"`); load the very same file into a `WKWebView` on iOS and a `WebView` on Android.
- `reader.css`: the look of painted highlights (`mark.th-highlight`), with colour variables a theme can override.
- `test/`: fixture-based tests, `node --test 'reader/test/**/*.test.js'` (needs `npm install` at the repo root for jsdom).

Because every platform runs this code on the same `content_html`, offsets
never disagree between web and apps.

## The contract

A highlight stores three things (see the overview and `docs/openapi.yml`):

```json
{
  "quote": { "exact": "the highlighted text", "prefix": "up to 32 chars before", "suffix": "up to 32 chars after" },
  "position": { "start": 1234, "end": 1254 },
  "content_version": "sha256 of the content_html the highlight was made on"
}
```

`position` offsets are into the **normalized text** of the article root: its
`textContent` with every run of whitespace collapsed to one space and the
ends trimmed (`normalizeText`). `quote.exact` is a slice of that text, so it
never contains newlines or double spaces.

Re-anchoring (`anchor`) tries, in order:

1. **position**, when the highlight's `content_version` equals the version being shown and the text at `position` equals `quote.exact`;
2. **quote**, an exact search for `quote.exact`; when it occurs more than once, the occurrence whose surroundings match `prefix` and `suffix` best (nearest the stored position on a tie);
3. **loose**, the quote's letters and digits alone, lowercased, searched in the text's letters and digits: spacing, punctuation and case may differ ("York - not" finds "York—not", "fauna . . ." finds "fauna...");
4. **fuzzy**, candidates taken from the prefix and suffix, from the quote's own first and last words, and from windows around the stored position, snapped to word boundaries, scored by bigram Dice similarity; the best above `0.75` wins;
5. otherwise the highlight is **orphaned**: not painted, but still listed with its text and comment. Nothing is silently lost.

Steps 2 to 4 compare text with typography folded (`foldTypography`: curly quotes, primes and dashes to their plain form, one character for one), so a quote saved as "can’t" finds "can't". Imported highlights (Instapaper, Kindle) carry only `quote.exact`, so these steps are what places them.

## API

```js
import { Reader } from "./reader.js"

const root = document.querySelector("article")
const reader = new Reader(root, {
  contentVersion: article.content_version,   // digest of the HTML in root
  onHighlightTap(id, { mark, event }) { /* show the popover for highlight id */ }
})

// Selection → selectors. Null when the selection is empty or outside root.
const selectors = reader.describeSelection(window.getSelection())
// → { quote: { exact, prefix, suffix }, position: { start, end } }
// Send to POST /api/v1/articles/:id/highlights together with content_version.
// describeSelection(selection, { snap: true }) widens it to whole words, the
// sentence's closing punctuation and a completed quotation mark or bracket
// (snapToWords); the iOS app highlights that.

// Paint stored highlights. Each needs id; quote/position/content_version;
// optional color ("yellow" default, "green", "blue", "pink", "purple") and
// comment (truthy adds data-comment="true" for the dotted underline).
const results = reader.paintAll(highlights)
// Map of String(id) → { start, end, method: "position" | "quote" | "loose" | "fuzzy" } or { orphaned: true }

reader.paint(highlight)          // one highlight; repainting replaces its marks
reader.remove(id)                // unpaint
reader.marks(id)                 // the <mark> elements, in order
reader.boundingRect(id)          // union of their client rects, for a popover
reader.scrollTo(id)              // scrollIntoView on the first mark
reader.rangeFor(position)        // a DOM Range over { start, end }

// Reading position, device-independent: the normalized offset of the first
// character visible at the top of the viewport (null in environments
// without caretPositionFromPoint / caretRangeFromPoint).
const position = reader.visiblePosition()
reader.scrollToPosition(position)

reader.text                      // the normalized text
reader.anchor(highlight)         // anchor without painting
reader.destroy()                 // remove the tap listener
```

Lower-level pieces are exported too: `normalizeText`, `foldTypography`, `TextIndex`,
`describeSelection(index, rangeOrSelection)`, `selectorsFor(text, start, end)`,
`anchor(index, highlight, contentVersion)`, `paint(index, start, end, { id, color, comment })`,
`unpaint(root, id)`, `marksFor(root, id)`, `similarity(a, b)`.

## Painting

`paint` wraps the passage in `<mark class="th-highlight" data-highlight-id="…" data-color="…">`,
one mark per text node touched, splitting text nodes at the edges and leaving
whitespace-only pieces alone. The root's text is unchanged, so selectors
computed before and after painting are identical, and overlapping highlights
simply nest. A formula (`<math>`) the passage touches is marked whole, with
one mark around it: a mark inside MathML changes how it is drawn. `remove` unwraps the marks and normalizes the text nodes back.

## Using it from iOS

Load `content_html` into a page that includes `reader.css` and
`reader.js` (as `<script type="module">`), then bridge through
`webkit.messageHandlers`:

```html
<link rel="stylesheet" href="reader.css">
<article id="article"><!-- content_html --></article>
<script type="module">
  import { Reader } from "./reader.js"
  const reader = new Reader(document.getElementById("article"), {
    contentVersion: CONTENT_VERSION,
    onHighlightTap: (id) => webkit.messageHandlers.highlightTapped.postMessage({ id, rect: reader.boundingRect(id) })
  })
  window.texthyperReader = reader
  document.addEventListener("selectionchange", () => {
    const selectors = reader.describeSelection(document.getSelection())
    webkit.messageHandlers.selectionChanged.postMessage(selectors)
  })
</script>
```

Native code then calls `window.texthyperReader.paintAll(json)`,
`.remove(id)`, `.visiblePosition()` and `.scrollToPosition(n)` through
`evaluateJavaScript`. Highlights made offline anchor the same way once the
article's `content_html` is on the device.

Android does the same with a `WebView`, posting through
`WebViewCompat.addWebMessageListener` instead of `webkit.messageHandlers`
(`android/app/src/main/java/com/texthyper/app/ui/reader/ReaderPage.kt`).
