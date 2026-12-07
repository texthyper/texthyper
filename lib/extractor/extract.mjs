// Turns a web page into an article. Reads the page HTML on stdin, takes the
// URL as the first argument, writes JSON to stdout:
//
//   node lib/extractor/extract.mjs https://example.com/post < page.html
//   → { title, author, site_name, published_at, excerpt, lead_image_url,
//       content_html, word_count, language, extractor }
//
// Defuddle does the work (docs/extraction.md has the comparison); when it
// finds next to nothing, Readability gets a turn, and the longer result wins.
// Sanitizing happens in Ruby afterwards (Article::Extraction), so nothing
// here is trusted.

import { JSDOM, VirtualConsole } from "jsdom"
import { Readability } from "@mozilla/readability"
import { Defuddle } from "defuddle/node"
import temml from "temml"

const MINIMUM_WORDS = 120

const url = process.argv[2]
if (!url) {
  process.stderr.write("usage: extract.mjs <url> < page.html\n")
  process.exit(2)
}

const CHROME_PATTERN = /\b(icon|logo|avatar|emoji|badge|toggle|share|social|sprite)\b/i
// A private-use character no page should contain (keepEmptyFormulaParts).
const PLACEHOLDER = "\uE000"
const html = await readStdin()
const virtualConsole = new VirtualConsole() // jsdom logs CSS parse errors otherwise

const result = await extract(html, url)
process.stdout.write(JSON.stringify(result))

async function extract(html, url) {
  const dom = new JSDOM(html, { url, virtualConsole })
  removeChrome(dom.window.document)
  keepAnchors(dom.window.document)
  keepTableHeaders(dom.window.document)
  keepFormulaAlignment(dom.window.document)
  keepEmptyFormulaParts(dom.window.document)
  if (/(^|\.)gwern\.net$/.test(new URL(url).hostname)) removeAnnotations(dom.window.document)
  flattenSections(dom.window.document)
  const result = await extractContent(dom.serialize(), url)
  const content = typesetFormulas(result.content_html?.replaceAll(PLACEHOLDER, ""))
  return { ...result, content_html: content, favicon_url: faviconUrl(dom.window.document, url) }
}

// Images that are site chrome by their own or their parent's class name:
// theme toggles, logos, share buttons. Done before extraction because the
// extractors strip class attributes.
function removeChrome(document) {
  document.querySelectorAll("img, svg, picture").forEach((node) => {
    if (node.closest("figure")) return
    const classes = [node.getAttribute("class"), node.parentElement?.getAttribute("class"), node.getAttribute("alt")].join(" ")
    if (CHROME_PATTERN.test(classes)) node.remove()
  })
}

// Footnote targets. Old pages anchor them with <a name>, which the
// extractors drop along with ids; an href survives, so the anchor is
// carried through as a link the sanitizer turns back into an id.
function keepAnchors(document) {
  document.querySelectorAll("a[name]:not([href])").forEach((anchor) => anchor.setAttribute("href", `#th-anchor:${anchor.getAttribute("name")}`))
}

// Pandoc marks a table's heading row <tr class="header">, which Defuddle
// takes for a page header and removes, leaving the columns unlabelled.
function keepTableHeaders(document) {
  document.querySelectorAll("table :is(thead, tr, th, td).header").forEach((node) => node.classList.remove("header"))
}

// Wikipedia aligns the columns of a multi-line formula (the "=" signs
// under each other) with classes; the attribute survives extraction.
function keepFormulaAlignment(document) {
  const sides = { l: "left", r: "right", c: "center" }
  document.querySelectorAll("mtd[class*=mwe-math-columnalign-]").forEach((cell) => {
    const side = sides[cell.getAttribute("class").match(/mwe-math-columnalign-([lrc])\b/)?.[1]]
    if (side) cell.setAttribute("columnalign", side)
  })
}

// Defuddle removes elements with nothing in them. In a formula those carry
// meaning: a spacer, the empty first cell that puts a continuation line
// under the "=", the missing base of a subscript. They hold a placeholder
// through extraction, which comes out again afterwards.
function keepEmptyFormulaParts(document) {
  document.querySelectorAll("math *").forEach((node) => {
    if (!node.childElementCount && !node.textContent.trim() && !node.closest("annotation, annotation-xml")) node.textContent = PLACEHOLDER
  })
}

// A page that leaves its TeX for MathJax or KaTeX to draw in the browser
// ("$x^2$" in the text) comes out of Defuddle as <math> holding that TeX,
// which no browser draws. Temml turns it into MathML; what it cannot read
// stays as the TeX the author wrote.
function typesetFormulas(html) {
  if (!html?.includes("data-latex")) return html
  const { document } = new JSDOM(`<body>${html}</body>`).window
  document.querySelectorAll("math[data-latex]").forEach((formula) => {
    if (formula.childElementCount) return
    const tex = formula.getAttribute("data-latex").trim()
    const block = formula.getAttribute("display") === "block"
    // \begin{align} in the middle of a paragraph only typesets as display.
    const typeset = [block, true].map((displayMode) => {
      try { return temml.renderToString(tex, { displayMode, throwOnError: true }) } catch { return null }
    }).find(Boolean)
    if (typeset) formula.outerHTML = typeset
    else formula.replaceWith(tex)
  })
  // Temml aligns columns with classes, like Wikipedia.
  document.querySelectorAll("mtd.tml-left, mtd.tml-right").forEach((cell) => {
    cell.setAttribute("columnalign", cell.classList.contains("tml-left") ? "left" : "right")
  })
  return document.body.innerHTML
}

// Pandoc wraps each heading and its text in <section class="levelN">. A
// short one that is mostly links ("Further reading") scores as navigation
// in Defuddle and disappears, so the wrappers go and the text stays flat.
function flattenSections(document) {
  document.querySelectorAll("section:is(.level1, .level2, .level3, .level4, .level5, .level6)").forEach((section) => {
    section.replaceWith(...section.childNodes)
  })
}

// gwern.net writes into its text what only makes sense on the live site:
// how long ago each year was ("2010" plus a subscript "16ya", stale in an
// archived copy), prices restated in today's dollars, and closing sections
// that load their lists with JavaScript. The text goes back to what the
// author wrote.
function removeAnnotations(document) {
  document.querySelectorAll(".inflation-adjusted").forEach((amount) => {
    const original = amount.querySelector(".subsup sup")
    if (!original) return
    amount.textContent = original.textContent
    amount.removeAttribute("title")
  })
  document.querySelectorAll(".date-range").forEach((range) => {
    range.querySelectorAll(".subsup").forEach((between) => between.replaceWith(between.querySelector("sup")?.textContent || "–"))
    range.querySelectorAll("sub").forEach((ago) => ago.remove())
    range.removeAttribute("title")
  })
  document.querySelectorAll("#backlinks-section, #similars-section, #link-bibliography-section").forEach((section) => section.remove())
}

async function extractContent(html, url) {
  const defuddled = await tryDefuddle(html, url)
  const defuddledWords = countWords(defuddled?.content_html)
  if (defuddled && defuddledWords >= MINIMUM_WORDS) return defuddled

  const readable = tryReadability(html, url)
  const readableWords = countWords(readable?.content_html)
  if (readable && readableWords > defuddledWords) {
    // Keep Defuddle's metadata where Readability has none; it reads more sources.
    return { ...defuddled, ...stripEmpty(readable), extractor: "readability" }
  }
  if (defuddled) return defuddled
  throw new Error("Nothing extractable")
}

async function tryDefuddle(html, url) {
  try {
    const result = await Defuddle(html, url, { removeExactSelectors: true, removePartialSelectors: true })
    return {
      title: result.title || "",
      author: result.author || "",
      site_name: result.site || "",
      published_at: result.published || "",
      excerpt: result.description || "",
      lead_image_url: result.image || "",
      language: result.language || "",
      content_html: result.content || "",
      word_count: countWords(result.content),
      extractor: result.extractorType ? `defuddle:${result.extractorType}` : "defuddle"
    }
  } catch (error) {
    process.stderr.write(`defuddle: ${error.message}\n`)
    return null
  }
}

function tryReadability(html, url) {
  try {
    const dom = new JSDOM(html, { url, virtualConsole })
    const article = new Readability(dom.window.document, { keepClasses: false }).parse()
    if (!article) return null
    return {
      title: article.title || "",
      author: article.byline || "",
      site_name: article.siteName || "",
      published_at: article.publishedTime || "",
      excerpt: article.excerpt || "",
      lead_image_url: "",
      language: article.lang || "",
      content_html: article.content || "",
      word_count: countWords(article.content)
    }
  } catch (error) {
    process.stderr.write(`readability: ${error.message}\n`)
    return null
  }
}

// The site's icon for list rows: the largest declared icon, else /favicon.ico.
function faviconUrl(document, url) {
  try {
    const links = [...document.querySelectorAll('link[rel~="icon"], link[rel="apple-touch-icon"], link[rel="apple-touch-icon-precomposed"]')]
    const scored = links
      .filter((link) => link.getAttribute("href"))
      .map((link) => ({ href: link.href, size: parseInt((link.getAttribute("sizes") || "").split("x")[0], 10) || (link.rel.includes("apple") ? 180 : 32) }))
      .filter((link) => link.size <= 512)
      .sort((a, b) => b.size - a.size)
    if (scored[0]) return scored[0].href
    return new URL("/favicon.ico", url).href
  } catch {
    return ""
  }
}

function countWords(content) {
  if (!content) return 0
  const text = new JSDOM(`<body>${content}</body>`, { virtualConsole }).window.document.body.textContent
  return text.trim().split(/\s+/).filter(Boolean).length
}

function stripEmpty(object) {
  return Object.fromEntries(Object.entries(object).filter(([, value]) => value !== "" && value !== null && value !== undefined))
}

function readStdin() {
  return new Promise((resolve, reject) => {
    const chunks = []
    process.stdin.on("data", (chunk) => chunks.push(chunk))
    process.stdin.on("end", () => resolve(Buffer.concat(chunks).toString("utf8")))
    process.stdin.on("error", reject)
  })
}
