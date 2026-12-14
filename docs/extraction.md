# Extraction

How a saved page becomes an article: the comparison that picked the
extractor, and how the pipeline runs.

## The comparison (2026-10-26)

Candidates: [Defuddle](https://github.com/kepano/defuddle) 0.19 (kepano, behind
Obsidian Web Clipper), [@mozilla/readability](https://github.com/mozilla/readability)
0.6 on jsdom (Firefox Reader View), and `ruby-readability` for completeness.
Each ran on the same 22 fetched pages (plain `fetch` with a Safari user
agent, no JavaScript), chosen for variety: First Round Review, Paul Graham,
two Substacks and two newsletters, LessWrong, a Rails guide, Julia Evans
(code), Wait But Why (images), Wikipedia, Stratechery, Joel on Software,
gwern.net, a GitHub README, and two that refused (The Atlantic 403, a 404).
The script is reproducible: fetch, run both, count words, images and `<pre>`
blocks, compare bylines and dates, then eyeball the HTML.

| Page | Readability | Defuddle | Notes |
|---|---|---|---|
| review.firstround.com | 7044 words, 16 images, byline, date | 7055, 11 images, byline, date | Both good; Readability kept author photos too |
| paulgraham.com | 11619 words as 231 `<p>` | 11822 words as `<font>` and `<br><br>` | Readability normalizes legacy markup; Defuddle keeps it, and the sanitizer turns the double breaks into paragraphs |
| nothinghuman.substack.com | good | good (Substack extractor) | Equal |
| henrikkarlsson.xyz | good | good | Equal |
| guzey.com | no date | date found | |
| julian.com | 0 images | 3 images | |
| lesswrong.com | **8 words (failed)** | 2748 words, byline, date | Content lost by Readability |
| nav.al, newsletter.posthog.com, guides.rubyonrails.org, jvns.ca, waitbutwhy.com, gwern.net, github.com | good | good | Code blocks and images survive in both |
| alexwest.co | **wrong section (the credits)** | whole page, 36 images | |
| joelonsoftware.com | byline "About the author." | byline "Joel Spolsky" | |
| en.wikipedia.org | good | good (Wikipedia extractor) | |
| theatlantic.com (403), weskao (404) | 64 / 6 words | 64 / 210 words | Both report the error page; the job marks these `failed` from the HTTP status |

`ruby-readability` (last meaningful release years ago, Nokogiri-based port of
the old arc90 algorithm) was dropped before the table: no metadata beyond the
title, no handling of modern layouts, and nobody maintains it.

Speed: both run in 200–700 ms per page in Node including jsdom parsing;
Defuddle is marginally slower on the 300 KB pages.

## The choice

**Defuddle, with Readability as a fallback**, in one Node script the Rails
job shells out to (`lib/extractor/extract.mjs`). Defuddle lost no content on
any page and read more metadata (bylines, dates, lead images, site-specific
extractors for Substack and Wikipedia); Readability failed outright on two
pages, which is the failure that App Store reviews of Instapaper complain
about most ("saved with only a headline"). Readability's one advantage, tidier
markup on legacy pages, is cosmetic. When Defuddle finds fewer than 120 words
the script runs Readability too and keeps the longer result, with Defuddle's
metadata filled in underneath.

The browser extension does not extract; it sends the rendered DOM and the
server runs the same script, so a page saved from the extension and one saved
by URL come out identical, and extraction fixes land in one place. Running
Defuddle in the extension as well (it ships a browser bundle) stays possible
if offline saving ever matters.

## The pipeline

`ArticleExtractionJob` runs after every save (`Article#extract_later`). Each
account is paced (`User::ExtractionPacing`): past a burst, extractions wait
their turn, and imports and bulk retries wait separately from new saves.

1. **Fetch**, unless the client sent HTML (`original_source: "client"`): `Article::Fetcher` downloads the URL with a browser user agent, following redirects, 10 MB cap, 20 s timeout. Non-2xx responses fail the article with the status in `error_message`.
2. **Archive the original**: the page HTML is gzipped into `articles.original_html_gz`.
3. **Extract**: `Article::Extractor` pipes the HTML into `node lib/extractor/extract.mjs <url>` and parses the JSON. The script first repairs what Defuddle is known to get wrong (below).
4. **Sanitize**: `Article::Sanitizer` runs Rails' safe-list sanitizer with an allowlist of article tags and attributes (`class`, `id`, `style` and scripts are gone; `<picture>` collapses to its `<img>`), resolves relative URLs against the page URL and drops tracking pixels. It also tidies what extraction leaves behind: a one-row layout table (`role="presentation"`) becomes plain blocks, a paragraph that repeats the caption of the figure before it goes, list items holding only a small unlabelled icon go, footnote numbers in a row are set apart, and a table cell that holds a single paragraph holds its text.
5. **Archive images**: every `<img>` (and the lead image) is downloaded (5 MB cap each, 20 images at most) into Active Storage and its `src` rewritten to our proxy URL, so the article reads the same when the source is gone. Failed images keep their original URL.
6. **Finish**: `content_text` (for search), `word_count`, `content_version` (SHA-256 of `content_html`), `status: "ready"`.

### Before Defuddle sees the page

Defuddle decides by class names and link density, so some content has to be
protected and some site furniture removed while the classes are still there.
Each rule in `extract.mjs` came from a reader's report:

- Site chrome images (theme toggles, logos) go, by class name.
- `<a name>` footnote targets are carried through as links.
- Pandoc pages (gwern.net and many academic sites): `<tr class="header">` loses its class, because Defuddle removes `.header` and with it the table's heading row; `<section class="levelN">` wrappers are unwrapped, because a short section of links scores as navigation and disappears.
- Formulas (`<math>`): Wikipedia's column alignment classes become `columnalign` attributes, and empty elements inside a formula (spacers, the empty cell that lines a continuation up under the "=") hold a placeholder character through Defuddle, which removes empty elements; it comes out again afterwards.
- gwern.net only (by host): the "years ago" subscripts after every year, prices restated in today's dollars (the original amount goes back) and the Backlinks, Similar Links and Bibliography sections that only load with JavaScript.

### Posts on X

A short post's page reads as X's "Log in or sign up" panel to both
extractors, so `Article::XPost` reads the post from the page instead (the
post the page is about, its text, links and pictures). Readers mostly save
a post for the page it links to: when a post of up to 80 words shares
exactly one link that leaves X, that page is fetched and extracted, and the
article is that page (title, author, site, images) with the post quoted
above it and linked. The article keeps the post's URL, and its stored
original is the post's page, so the linked page is fetched again on every
extraction. When it can't be fetched or extracted, or the post has no such
link, the post itself is the article. Long posts and X's own articles are
marked up differently and already extract well; they are left to the
extractor. A page saved from a logged-in browser may be marked up
differently too, and then also goes through the extractor as before.

### Google Docs

The Docs editor draws a document's text on a canvas, so its page (fetched,
or sent by the extension) holds only the ruler, the menus and a
screen-reader notice. `Article::GoogleDoc` reads the same document's
`/mobilebasic` view instead, which is plain HTML with the whole text, its
title and its images (`/export?format=html` has the text too, but no title
and its images inline as base64). A stored editor page (it contains
`kix-appview`) is ignored and the Doc fetched. A Doc that isn't shared
publicly answers 401 (or with a page that isn't the plain view, which has
a `doc-content` container), and the article fails with a note on how to save
it. A Doc never comes from the Wayback Machine, which only keeps the editor.
The browser extension and the iOS share extension fetch `/mobilebasic` from
the open Doc itself, with the reader's Google login, so a private Doc saved
from them keeps its text. Slides, Sheets and Drive files are not handled yet.

### Formulas

Defuddle turns what MathJax, KaTeX and Wikipedia put on a page into `<math>`
elements. Where a page leaves raw TeX for the browser to typeset, Defuddle
only wraps the TeX; `extract.mjs` then typesets it with Temml, and TeX that
Temml cannot read stays in the text as written.

The sanitizer keeps presentation MathML only (`MATH_TAGS`, `MATH_ATTRIBUTES`
in `Article::Sanitizer`): no `annotation-xml`, `mglyph`, `maction`, links,
ids or styles, and inside `<math>` anything that is not one of those
elements is reduced to its text. `content_html` is rendered as trusted HTML
and MathML is what many sanitizer bypasses are built from, so widen these
lists with care, and add a case to the "nothing but presentation MathML"
test. Every display formula, and an inline one longer than 40 characters, sits in
`<span data-formula>`: the readers scroll that sideways when the formula is
wider than the column (a formula cannot wrap, and WebKit cannot scroll
`<math>` itself). The web views draw MathML themselves; nothing is loaded
to render it.

To check a reported article, pipe its stored original (`articles.original_html_gz`)
through the script and compare the words of the page's body with the result;
anything missing or added shows up in a word diff.

Any exception leaves the article listed with `status: "failed"`, the original
URL and the error message; "Retry" on the article runs the job again.

Node must be on the PATH of the worker (`bin/jobs`); the Dockerfile installs
Node 22 and the production `node_modules`.
