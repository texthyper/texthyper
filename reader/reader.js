// Texthyper's reader module: turns a selection into highlight selectors,
// finds a stored highlight again in the article (even after the article was
// re-extracted) and paints it. One plain ES module, no dependencies, used by
// the web reader (through importmap) and by the iOS app inside its WKWebView,
// so both compute the same offsets on the same HTML. See reader/README.md.
//
// A highlight is anchored with the W3C Web Annotation selectors:
//   quote:    { exact, prefix, suffix }   the text plus up to 32 chars either side
//   position: { start, end }              offsets into the normalized text
// The normalized text is the article root's textContent with whitespace runs
// collapsed to one space and trimmed (normalizeText).

export const CONTEXT_LENGTH = 32
export const FUZZY_THRESHOLD = 0.75
export const HIGHLIGHT_SELECTOR = "mark[data-highlight-id]"
// What a double tap highlights whole: text paragraphs and list items, not
// headings, captions, code or tables.
const PARAGRAPH_SELECTOR = "p, li"
const NOT_A_PARAGRAPH = "h1, h2, h3, h4, h5, h6, figure, figcaption, pre, table, [data-formula]"
// How soon and how close a second tap must land to make a double tap.
const DOUBLE_TAP_MS = 350
const DOUBLE_TAP_DISTANCE = 30
export const DEFAULT_COLOR = "yellow"

const TEXT_NODE = 3
const ELEMENT_NODE = 1
const DOCUMENT_NODE = 9
const DOCUMENT_FRAGMENT_NODE = 11
const WHITESPACE = /\s/
const WORD_CHAR = /[\p{L}\p{N}\p{M}'’-]/u
const LOOSE_CHAR = /[\p{L}\p{N}]/u
const LOOSE_MINIMUM = 4
const LETTER = /[\p{L}\p{N}\p{M}]/u

export function normalizeText(text) {
  return text.replace(/\s+/g, " ").trim()
}

// Typographic variants folded to their plain form, one character for one, so
// offsets into the folded text are offsets into the text. A quote saved as
// "can’t" still finds "can't": Instapaper and Kindle exports, and extractors,
// disagree about curly quotes and dashes.
const TYPOGRAPHIC_VARIANTS = /[‘’‚‛′`´“”„‟″‐‑‒–—―−]/g
const PLAIN_FORMS = { "“": "\"", "”": "\"", "„": "\"", "‟": "\"", "″": "\"", "‐": "-", "‑": "-", "‒": "-", "–": "-", "—": "-", "―": "-", "−": "-" }

export function foldTypography(text) {
  return text.replace(TYPOGRAPHIC_VARIANTS, (ch) => PLAIN_FORMS[ch] ?? "'")
}

// The normalized text of a root element and, for every character in it, the
// text node and offset it came from. Built once per DOM state; the Reader
// rebuilds it after painting or removing marks (which split and merge text
// nodes but never change the text).
export class TextIndex {
  constructor(root) {
    this.root = root
    this.text = ""
    this.points = []
    this.textNodes = []
    this.ordinals = new Map()
    this.nodeRanges = new Map()
    this.#build()
  }

  get length() {
    return this.text.length
  }

  // The text with typography folded (foldTypography): same length, same offsets.
  get folded() {
    return (this.#folded ??= foldTypography(this.text))
  }

  #folded

  // Only the letters and digits of the text, lowercased, and for each the
  // offset it came from: what a passage still reads as when spacing,
  // punctuation and case differ.
  get loose() {
    return (this.#loose ??= looseForm(this.text))
  }

  #loose

  #build() {
    const chars = []
    const points = this.points
    let ordinal = 0

    const visit = (node) => {
      this.ordinals.set(node, ordinal++)
      if (node.nodeType === TEXT_NODE) {
        this.textNodes.push(node)
        const data = node.data
        const first = chars.length
        for (let i = 0; i < data.length; i++) {
          const ch = data[i]
          if (WHITESPACE.test(ch)) {
            if (chars.length > 0 && chars[chars.length - 1] !== " ") {
              chars.push(" ")
              points.push({ node, offset: i })
            }
          } else {
            chars.push(ch)
            points.push({ node, offset: i })
          }
        }
        this.nodeRanges.set(node, [first, chars.length])
      } else if (node.nodeType === ELEMENT_NODE || node.nodeType === DOCUMENT_NODE || node.nodeType === DOCUMENT_FRAGMENT_NODE) {
        for (const child of Array.from(node.childNodes)) visit(child)
      }
    }
    visit(this.root)

    if (chars.length > 0 && chars[chars.length - 1] === " ") {
      chars.pop()
      points.pop()
      // The trailing space belonged to the last text node's range; shrink it.
      const last = this.textNodes[this.textNodes.length - 1]
      const range = this.nodeRanges.get(last)
      if (range && range[1] > chars.length) range[1] = chars.length
    }
    this.text = chars.join("")
  }

  // The normalized offset of a DOM point (container, offset), as a Range or
  // Selection gives it. Points inside collapsed whitespace, or in elements,
  // resolve to the next character. Returns null for points outside the root.
  indexOf(container, offset) {
    if (!this.ordinals.has(container)) return null
    const [node, nodeOffset] = this.#textPoint(container, offset)
    if (!node) return this.text.length
    const range = this.nodeRanges.get(node)
    if (!range) return this.text.length
    for (let i = range[0]; i < range[1]; i++) {
      if (this.points[i].offset >= nodeOffset) return i
    }
    return range[1]
  }

  // The DOM point where the character at a normalized offset starts.
  pointAt(index) {
    if (index < 0 || index >= this.points.length) return null
    const { node, offset } = this.points[index]
    return { node, offset }
  }

  // The DOM point just after the character at a normalized offset.
  pointAfter(index) {
    if (index < 0 || index >= this.points.length) return null
    const { node, offset } = this.points[index]
    return { node, offset: offset + 1 }
  }

  // The text nodes a span of normalized text touches, in document order.
  textNodesBetween(start, end) {
    const first = this.points[start]?.node
    const last = this.points[end - 1]?.node
    if (!first || !last) return []
    const from = this.textNodes.indexOf(first)
    const to = this.textNodes.indexOf(last)
    return this.textNodes.slice(from, to + 1)
  }

  #textPoint(container, offset) {
    if (container.nodeType === TEXT_NODE) return [container, offset]

    const children = container.childNodes
    if (offset < children.length) {
      const child = children[offset]
      return [this.#firstTextNodeAtOrAfter(child), 0]
    }
    for (let i = this.textNodes.length - 1; i >= 0; i--) {
      const node = this.textNodes[i]
      if (container.contains(node)) return [node, node.data.length]
    }
    return [this.#firstTextNodeAtOrAfter(container, true), 0]
  }

  #firstTextNodeAtOrAfter(node, after = false) {
    const ordinal = this.ordinals.get(node)
    if (ordinal === undefined) return null
    for (const textNode of this.textNodes) {
      const candidate = this.ordinals.get(textNode)
      if (candidate > ordinal || (!after && candidate === ordinal)) {
        if (after && node.contains(textNode)) continue
        return textNode
      }
    }
    return null
  }
}

// --- Selectors ---------------------------------------------------------------

// Describes a Range or Selection inside the root as highlight selectors.
// Leading and trailing whitespace is dropped. Returns null when the selection
// is empty or not inside the root. With `snap`, the span is widened the way a
// reader means it (see snapToWords).
export function describeSelection(index, selection, { snap = false } = {}) {
  const range = toRange(selection)
  if (!range) return null

  let start = index.indexOf(range.startContainer, range.startOffset)
  let end = index.indexOf(range.endContainer, range.endOffset)
  if (start === null || end === null) return null
  if (end < start) [start, end] = [end, start]

  const text = index.text
  while (start < end && text[start] === " ") start++
  while (end > start && text[end - 1] === " ") end--
  if (start >= end) return null

  if (snap) [start, end] = snapToWords(text, start, end)
  return selectorsFor(text, start, end)
}

const SENTENCE_END = /^[.!?…]+(?=$|[\s”"’')\]])/
const PAIRS = [["“", "”"], ["(", ")"], ["[", "]"]]

// Widens a span so a highlight never starts or stops mid-word, takes the
// sentence's closing punctuation along when the span runs up to it, and
// completes a quotation mark or bracket whose partner is already inside.
// Returns [start, end].
export function snapToWords(text, start, end) {
  while (start > 0 && WORD_CHAR.test(text[start]) && WORD_CHAR.test(text[start - 1])) start--
  while (end < text.length && WORD_CHAR.test(text[end - 1]) && WORD_CHAR.test(text[end])) end++

  const stop = text.slice(end, end + 8).match(SENTENCE_END)
  if (stop) end += stop[0].length

  const count = (ch) => text.slice(start, end).split(ch).length - 1
  for (const [open, close] of PAIRS) {
    if (text[end] === close && count(open) > count(close)) end++
    if (text[start - 1] === open && count(close) > count(open)) start--
  }
  if (text[end] === '"' && count('"') % 2 === 1) end++
  else if (text[start - 1] === '"' && count('"') % 2 === 1) start--

  return [start, end]
}

export function selectorsFor(text, start, end) {
  return {
    quote: {
      exact: text.slice(start, end),
      prefix: text.slice(Math.max(0, start - CONTEXT_LENGTH), start),
      suffix: text.slice(end, end + CONTEXT_LENGTH)
    },
    position: { start, end }
  }
}

function toRange(selection) {
  if (!selection) return null
  if (typeof selection.rangeCount === "number") {
    if (selection.rangeCount === 0 || selection.isCollapsed) return null
    return selection.getRangeAt(0)
  }
  if ("startContainer" in selection) return selection
  return null
}

// --- Anchoring ---------------------------------------------------------------

// Finds a highlight's passage in the text. Returns { start, end, method }
// with method "position", "quote", "loose" or "fuzzy", or null when the passage is
// gone (the highlight is then orphaned: kept, listed, but not painted).
//
//   highlight.quote            { exact, prefix, suffix }
//   highlight.position         { start, end }
//   highlight.content_version  digest of the HTML the highlight was made on
//   contentVersion             digest of the HTML being shown now
export function anchor(index, highlight, contentVersion = null) {
  const position = highlight.position || null
  const madeOn = highlight.content_version ?? highlight.contentVersion ?? null
  const exact = highlight.quote?.exact ? foldTypography(normalizeText(highlight.quote.exact)) : null

  if (position && madeOn && contentVersion && madeOn === contentVersion) {
    const found = index.folded.slice(position.start, position.end)
    if (found.length > 0 && (!exact || found === exact)) {
      return { start: position.start, end: position.end, method: "position" }
    }
  }

  // Quote and fuzzy matching run on folded text, so typography never
  // decides whether a passage is found.
  const text = index.folded
  const quote = { ...highlight.quote, exact }

  if (!exact) {
    if (position && position.end <= text.length && position.start < position.end) {
      return { start: position.start, end: position.end, method: "position" }
    }
    return null
  }

  const matches = allIndexesOf(text, exact)
  if (matches.length > 0) {
    const start = bestMatch(text, matches, exact.length, quote, position)
    return { start, end: start + exact.length, method: "quote" }
  }

  const loose = looseFind(index, exact, position, quote)
  if (loose) return { ...loose, method: "loose" }

  const fuzzy = fuzzyFind(text, quote, position)
  return fuzzy ? { ...fuzzy, method: "fuzzy" } : null
}

// The quote matched on letters and digits alone (TextIndex#loose), for a
// passage whose spacing or punctuation changed: "York - not" for
// "York—not", "fauna . . ." for "fauna...", "Why?" for "“Why?”". A match
// must start and end on word boundaries; among several, the surroundings
// decide as in the quote step. Punctuation the quote starts or ends with is
// taken along where the text has it too.
function looseFind(index, exact, position, quote) {
  const needle = looseForm(exact).text
  if (needle.length < LOOSE_MINIMUM) return null

  const text = index.folded
  const { text: loose, offsets } = index.loose
  const spans = []
  for (const at of allIndexesOf(loose, needle)) {
    const start = offsets[at]
    const last = offsets[at + needle.length - 1]
    const end = last + (text.codePointAt(last) > 0xffff ? 2 : 1)
    if (LETTER.test(text[start - 1] ?? " ") || LETTER.test(text[end] ?? " ")) continue
    spans.push([start, end])
  }
  if (spans.length === 0) return null
  let [start, end] = bestSpan(text, spans, quote, position)

  const lead = exact.match(/^[^\p{L}\p{N}\s]*/u)[0]
  const trail = exact.match(/[^\p{L}\p{N}]*$/u)[0]
  while (start > 0 && text[start - 1] !== " " && lead.includes(text[start - 1])) start--
  while (end < text.length && text[end] !== " " && trail.includes(text[end])) end++
  return { start, end }
}

// The letters and digits of a text, lowercased, with the offset each came
// from (a letter outside the BMP keeps its two code units, both mapped).
function looseForm(text) {
  let loose = ""
  const offsets = []
  for (let i = 0; i < text.length; ) {
    const ch = String.fromCodePoint(text.codePointAt(i))
    if (LOOSE_CHAR.test(ch)) {
      const lower = ch.toLowerCase()
      const kept = lower.length === ch.length ? lower : ch
      loose += kept
      for (let k = 0; k < kept.length; k++) offsets.push(i)
    }
    i += ch.length
  }
  return { text: loose, offsets }
}

function allIndexesOf(text, needle) {
  const result = []
  let from = 0
  while (from <= text.length - needle.length) {
    const at = text.indexOf(needle, from)
    if (at === -1) break
    result.push(at)
    from = at + 1
  }
  return result
}

// Among several occurrences of the quote, the one whose surroundings match
// the stored prefix and suffix best; ties go to the one nearest the stored
// position.
function bestMatch(text, matches, length, quote, position) {
  return bestSpan(text, matches.map((at) => [at, at + length]), quote, position)[0]
}

function bestSpan(text, spans, quote, position) {
  if (spans.length === 1) return spans[0]
  let best = spans[0]
  let bestScore = -Infinity
  for (const span of spans) {
    let score = contextScore(text, span[0], span[1], quote)
    if (position) score -= Math.abs(span[0] - position.start) / Math.max(text.length, 1)
    if (score > bestScore) {
      best = span
      bestScore = score
    }
  }
  return best
}

// Whitespace is collapsed but not trimmed: the space a prefix ends with is
// part of the context.
function contextScore(text, start, end, quote) {
  const prefix = quote.prefix ? foldTypography(quote.prefix.replace(/\s+/g, " ")) : ""
  const suffix = quote.suffix ? foldTypography(quote.suffix.replace(/\s+/g, " ")) : ""
  let score = 0
  for (let i = 1; i <= prefix.length; i++) {
    if (text[start - i] === prefix[prefix.length - i]) score++
    else break
  }
  for (let i = 0; i < suffix.length; i++) {
    if (text[end + i] === suffix[i]) score++
    else break
  }
  return score
}

// Approximate search when the exact text is gone (a typo fixed, a word
// changed by a re-extraction). Candidates come from the prefix and suffix,
// then from windows around the stored position; the best Dice similarity
// above FUZZY_THRESHOLD wins.
function fuzzyFind(text, quote, position) {
  const exact = quote.exact
  const prefix = quote.prefix ? foldTypography(normalizeText(quote.prefix)) : ""
  const suffix = quote.suffix ? foldTypography(normalizeText(quote.suffix)) : ""
  const candidates = []
  const slack = Math.max(16, Math.round(exact.length * 0.5))

  if (prefix.length >= 8) {
    for (const at of allIndexesOf(text, prefix)) {
      const start = at + prefix.length
      if (suffix.length >= 8) {
        const from = Math.max(start, start + exact.length - slack)
        const found = text.indexOf(suffix, from)
        if (found !== -1 && found <= start + exact.length + slack) {
          candidates.push([start, found])
          continue
        }
      }
      candidates.push([start, Math.min(text.length, start + exact.length)])
    }
  }
  if (suffix.length >= 8) {
    for (const at of allIndexesOf(text, suffix)) {
      candidates.push([Math.max(0, at - exact.length), at])
    }
  }
  // The quote's own opening and closing words, for highlights stored without
  // context or position (imports): a passage with a word changed mid-way.
  const edge = Math.min(24, Math.floor(exact.length / 3))
  if (edge >= 8) {
    for (const at of allIndexesOf(text, exact.slice(0, edge))) {
      candidates.push([at, Math.min(text.length, at + exact.length)])
    }
    for (const at of allIndexesOf(text, exact.slice(-edge))) {
      candidates.push([Math.max(0, at + edge - exact.length), at + edge])
    }
  }
  if (position) {
    const span = Math.max(500, exact.length * 2)
    const from = Math.max(0, position.start - span)
    const to = Math.min(text.length - 1, position.start + span)
    for (let start = from; start <= to; start++) {
      if (start > 0 && text[start - 1] !== " ") continue
      candidates.push([start, Math.min(text.length, start + exact.length)])
    }
  }

  let best = null
  let bestScore = FUZZY_THRESHOLD
  for (const [rawStart, rawEnd] of candidates) {
    let start = rawStart
    let end = rawEnd
    while (start < end && text[start] === " ") start++
    while (end > start && text[end - 1] === " ") end--
    if (start >= end) continue
    // Snap to whole words: a candidate cut mid-word is never what was meant.
    // Punctuation is taken only where the stored text had it too.
    while (start > 0 && WORD_CHAR.test(text[start - 1])) start--
    while (end < text.length && WORD_CHAR.test(text[end])) end++
    if (!WORD_CHAR.test(exact[0]) && text[start - 1] === exact[0]) start--
    if (!WORD_CHAR.test(exact[exact.length - 1]) && text[end] === exact[exact.length - 1]) end++
    const score = similarity(text.slice(start, end), exact)
    if (score > bestScore) {
      best = { start, end }
      bestScore = score
    }
  }
  return best
}

// Sørensen–Dice coefficient over character bigrams.
export function similarity(a, b) {
  if (a === b) return 1
  if (a.length < 2 || b.length < 2) return 0
  const counts = new Map()
  for (let i = 0; i < a.length - 1; i++) {
    const bigram = a.slice(i, i + 2)
    counts.set(bigram, (counts.get(bigram) || 0) + 1)
  }
  let shared = 0
  for (let i = 0; i < b.length - 1; i++) {
    const bigram = b.slice(i, i + 2)
    const count = counts.get(bigram) || 0
    if (count > 0) {
      counts.set(bigram, count - 1)
      shared++
    }
  }
  return (2 * shared) / (a.length - 1 + b.length - 1)
}

// --- Painting ----------------------------------------------------------------

// Wraps the text between two normalized offsets in <mark> elements, one per
// text node touched. Text nodes are split at the edges; whitespace-only
// pieces are left alone. The root's text is unchanged, so offsets computed
// before and after painting agree.
export function paint(index, start, end, { id, color = DEFAULT_COLOR, comment = false } = {}) {
  const startPoint = index.pointAt(start)
  const endPoint = index.pointAfter(end - 1)
  if (!startPoint || !endPoint) return []

  const document = index.root.ownerDocument
  const marks = []
  const formulas = new Set()
  for (let node of index.textNodesBetween(start, end)) {
    const from = node === startPoint.node ? startPoint.offset : 0
    const to = node === endPoint.node ? endPoint.offset : node.data.length
    if (to <= from || node.data.slice(from, to).trim() === "") continue

    // A formula is marked whole, from outside: a <mark> inside MathML
    // changes how the formula is drawn.
    const formula = node.parentElement.closest("math")
    if (formula) {
      if (!formulas.has(formula)) marks.push(wrap(formula))
      formulas.add(formula)
      continue
    }

    if (to < node.data.length) node.splitText(to)
    if (from > 0) node = node.splitText(from)
    marks.push(wrap(node))
  }
  return marks

  function wrap(node) {
    const mark = document.createElement("mark")
    mark.className = "th-highlight"
    mark.dataset.highlightId = String(id)
    mark.dataset.color = color
    if (comment) mark.dataset.comment = "true"
    node.replaceWith(mark)
    mark.appendChild(node)
    return mark
  }
}

export function unpaint(root, id) {
  const marks = marksFor(root, id)
  for (const mark of marks) mark.replaceWith(...Array.from(mark.childNodes))
  if (marks.length > 0) root.normalize()
  return marks.length
}

export function marksFor(root, id) {
  return Array.from(root.querySelectorAll(HIGHLIGHT_SELECTOR)).filter((mark) => mark.dataset.highlightId === String(id))
}

// --- Reader ------------------------------------------------------------------

// Ties it together for one article root. Rebuilds the text index lazily
// after any painting, so callers never have to think about it.
//
//   const reader = new Reader(root, { contentVersion, onHighlightTap })
//   reader.describeSelection(window.getSelection())  → { quote, position } | null
//   reader.paintAll(highlights)                       → Map id → { method } | { orphaned: true }
//   reader.remove(id)
export class Reader {
  constructor(root, { contentVersion = null, onHighlightTap = null } = {}) {
    this.root = root
    this.contentVersion = contentVersion
    this.onHighlightTap = onHighlightTap
    this.results = new Map()
    this.#index = null
    this.#handleClick = (event) => {
      const mark = event.target?.closest?.(HIGHLIGHT_SELECTOR)
      if (mark && this.root.contains(mark) && this.onHighlightTap) {
        this.onHighlightTap(mark.dataset.highlightId, { mark, event })
      }
    }
    this.root.addEventListener("click", this.#handleClick)
  }

  #index
  #handleClick
  #lastTap = null

  get index() {
    if (!this.#index) this.#index = new TextIndex(this.root)
    return this.#index
  }

  get text() {
    return this.index.text
  }

  invalidate() {
    this.#index = null
  }

  describeSelection(selection, options) {
    return describeSelection(this.index, selection, options)
  }

  // The paragraph or list item around a node, as a highlight would cover it
  // whole; null outside the article and for what isn't running text.
  describeParagraph(node) {
    const element = node?.nodeType === 1 ? node : node?.parentElement
    const block = element?.closest?.(PARAGRAPH_SELECTOR)
    if (!block || !this.root.contains(block) || block.closest(NOT_A_PARAGRAPH)) return null
    const range = block.ownerDocument.createRange()
    range.selectNodeContents(block)
    // A list item's own text, not the list nested under it.
    const nested = [...block.children].find((child) => child.matches("ul, ol"))
    if (nested) range.setEndBefore(nested)
    return this.describeSelection(range)
  }

  // Called with every tap (a click's target and position): the paragraph,
  // as describeParagraph has it, when this tap is the second of two quick
  // ones on the same paragraph; otherwise null. The first tap has already
  // done whatever a tap does, so taps stay instant.
  doubleTap({ target, clientX, clientY }, now = performance.now()) {
    const block = target?.closest?.(PARAGRAPH_SELECTOR) ?? null
    const last = this.#lastTap
    this.#lastTap = { block, x: clientX, y: clientY, at: now }
    if (!block || !last || last.block !== block) return null
    if (now - last.at > DOUBLE_TAP_MS || Math.hypot(clientX - last.x, clientY - last.y) > DOUBLE_TAP_DISTANCE) return null
    this.#lastTap = null
    return this.describeParagraph(block)
  }

  anchor(highlight) {
    return anchor(this.index, highlight, this.contentVersion)
  }

  // Anchors and paints one highlight. Returns { start, end, method } or
  // { orphaned: true }; either way the result is kept in reader.results.
  paint(highlight) {
    const id = highlight.id
    if (marksFor(this.root, id).length > 0) this.remove(id)
    const found = this.anchor(highlight)
    const result = found ?? { orphaned: true }
    if (found) {
      paint(this.index, found.start, found.end, { id, color: highlight.color || DEFAULT_COLOR, comment: Boolean(highlight.comment) })
      this.invalidate()
    }
    this.results.set(String(id), result)
    return result
  }

  paintAll(highlights) {
    for (const highlight of highlights) this.paint(highlight)
    return this.results
  }

  remove(id) {
    const removed = unpaint(this.root, id)
    if (removed > 0) this.invalidate()
    this.results.delete(String(id))
    return removed
  }

  marks(id) {
    return marksFor(this.root, id)
  }

  // A DOM Range over a stored (or freshly described) position, for measuring
  // and scrolling. Null when the document has no Range support.
  rangeFor(position) {
    const document = this.root.ownerDocument
    if (!document.createRange) return null
    const start = this.index.pointAt(position.start)
    const end = this.index.pointAfter(position.end - 1)
    if (!start || !end) return null
    const range = document.createRange()
    range.setStart(start.node, start.offset)
    range.setEnd(end.node, end.offset)
    return range
  }

  // The bounding box of a painted highlight, for placing a popover.
  boundingRect(id) {
    const rects = this.marks(id).map((mark) => mark.getBoundingClientRect())
    if (rects.length === 0) return null
    const top = Math.min(...rects.map((r) => r.top))
    const left = Math.min(...rects.map((r) => r.left))
    const bottom = Math.max(...rects.map((r) => r.bottom))
    const right = Math.max(...rects.map((r) => r.right))
    return { top, left, bottom, right, width: right - left, height: bottom - top }
  }

  scrollTo(id, options = { block: "center", behavior: "smooth" }) {
    this.marks(id)[0]?.scrollIntoView(options)
  }

  // Reading position as a normalized offset: the first character visible at
  // the top of the viewport. Device-independent, so progress syncs between
  // web and iOS. Null where the browser can't hit-test text.
  visiblePosition(y = 0) {
    const document = this.root.ownerDocument
    const window = document.defaultView
    if (!window) return null
    const rect = this.root.getBoundingClientRect()
    const x = rect.left + Math.min(rect.width / 2, 40)
    const probeY = Math.max(y, rect.top, 0) + 1
    let container = null
    let offset = 0
    if (document.caretPositionFromPoint) {
      const caret = document.caretPositionFromPoint(x, probeY)
      if (caret) {
        container = caret.offsetNode
        offset = caret.offset
      }
    } else if (document.caretRangeFromPoint) {
      const range = document.caretRangeFromPoint(x, probeY)
      if (range) {
        container = range.startContainer
        offset = range.startOffset
      }
    }
    if (!container || !this.root.contains(container)) return null
    return this.index.indexOf(container, offset)
  }

  scrollToPosition(position, { behavior = "auto" } = {}) {
    const window = this.root.ownerDocument.defaultView
    const range = this.rangeFor({ start: position, end: position + 1 })
    if (!window || !range?.getBoundingClientRect) return false
    const top = range.getBoundingClientRect().top + window.scrollY
    window.scrollTo({ top, behavior })
    return true
  }

  destroy() {
    this.root.removeEventListener("click", this.#handleClick)
  }
}
