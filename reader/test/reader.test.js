import { test, describe } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { JSDOM } from "jsdom"
import {
  Reader, TextIndex, normalizeText, describeSelection, anchor, paint, unpaint, similarity, selectorsFor, snapToWords
} from "../reader.js"

const fixture = (name) => readFileSync(new URL(`./fixtures/${name}`, import.meta.url), "utf8")

function load(name = "article.html") {
  const dom = new JSDOM(`<!doctype html><html><body>${fixture(name)}</body></html>`)
  const root = dom.window.document.getElementById("article")
  return { dom, document: dom.window.document, root }
}

// A Range over a substring of the normalized text, built through the index
// the way a user's selection would land on the DOM.
function rangeOver(document, index, needle, { startSkew = 0, endSkew = 0 } = {}) {
  const start = index.text.indexOf(needle)
  assert.notEqual(start, -1, `fixture contains "${needle}"`)
  const from = index.pointAt(start + startSkew)
  const to = index.pointAfter(start + needle.length - 1 + endSkew)
  const range = document.createRange()
  range.setStart(from.node, from.offset)
  range.setEnd(to.node, to.offset)
  return range
}

describe("normalizeText", () => {
  test("collapses whitespace runs and trims", () => {
    assert.equal(normalizeText("  a \n\t b\u00a0 c  "), "a b c")
  })
})

describe("TextIndex", () => {
  test("text equals the normalized textContent of the root", () => {
    const { root } = load()
    const index = new TextIndex(root)
    assert.equal(index.text, normalizeText(root.textContent))
    assert.equal(index.points.length, index.text.length)
    assert.match(index.text, /^Self-Reliance By Ralph Waldo Emerson/)
    assert.match(index.text, /Figure 1: the chart that explains everything\. function priority/)
  })

  test("every point maps back to its character", () => {
    const { root } = load()
    const index = new TextIndex(root)
    for (let i = 0; i < index.text.length; i++) {
      const { node, offset } = index.pointAt(i)
      const ch = node.data[offset]
      if (index.text[i] === " ") assert.match(ch, /\s/)
      else assert.equal(ch, index.text[i])
    }
  })

  test("indexOf resolves text points, element points and collapsed whitespace", () => {
    const { root } = load()
    const index = new TextIndex(root)
    const h2 = root.querySelector("h2")
    assert.equal(index.indexOf(h2.firstChild, 0), 0)
    assert.equal(index.indexOf(h2, 0), 0)
    assert.equal(index.indexOf(h2, 1), "Self-Reliance".length)
    assert.equal(index.indexOf(root, root.childNodes.length), index.text.length)

    // The whitespace between </h2> and <p> is collapsed away; a point inside it
    // resolves to the next character.
    const gap = h2.nextSibling
    assert.equal(gap.nodeType, 3)
    assert.equal(index.indexOf(gap, 1), index.text.indexOf("By Ralph"))

    // The second paragraph's source has line breaks and indentation.
    const p = root.querySelectorAll("p")[1]
    const text = p.firstChild.data
    const at = text.indexOf("painter")
    assert.equal(index.text.slice(index.indexOf(p.firstChild, at), index.indexOf(p.firstChild, at) + 7), "painter")

    assert.equal(index.indexOf(root.ownerDocument.body, 0), null)
  })
})

describe("snapToWords", () => {
  const snap = (text, part) => {
    const start = text.indexOf(part)
    const [from, to] = snapToWords(text, start, start + part.length)
    return text.slice(from, to)
  }

  test("completes words cut at either end", () => {
    assert.equal(snap("Mornings are quiet, they say.", "ornings are qui"), "Mornings are quiet")
    assert.equal(snap("a well-known don’t-care rule", "known don"), "well-known don’t-care")
  })

  test("takes the closing punctuation of a sentence, not a comma or a decimal point", () => {
    assert.equal(snap("It works. Next one.", "It works"), "It works.")
    assert.equal(snap("Really?! Yes.", "Really"), "Really?!")
    assert.equal(snap("First, second.", "First"), "First")
    assert.equal(snap("It grew 3.5 percent.", "grew 3"), "grew 3")
  })

  test("completes a quotation or bracket whose partner is inside", () => {
    assert.equal(snap("He said “go home.” Then left.", "“go home"), "“go home.”")
    assert.equal(snap("He said “go home.” Then left.", "go home.”"), "“go home.”")
    assert.equal(snap("He said “go home.” Then left.", "home"), "home.")
    assert.equal(snap("a (small) thing", "(small"), "(small)")
    assert.equal(snap("a (small) thing", "small"), "small")
    assert.equal(snap('She said "no way" twice', '"no way'), '"no way"')
  })

  test("leaves a span of whole words alone", () => {
    assert.equal(snap("one two three four", "two three"), "two three")
  })
})

describe("describeSelection", () => {
  test("snaps to words when asked", () => {
    const { document, root } = load()
    const index = new TextIndex(root)
    const range = rangeOver(document, index, "o be great is to be misunderstoo")
    assert.equal(describeSelection(index, range).quote.exact, "o be great is to be misunderstoo")
    assert.equal(describeSelection(index, range, { snap: true }).quote.exact, "To be great is to be misunderstood.")
  })

  test("gives quote with context and position, across inline elements", () => {
    const { document, root } = load()
    const index = new TextIndex(root)
    const range = rangeOver(document, index, "pages of Emerson’s Essays, here’s the")
    const selectors = describeSelection(index, range)
    assert.deepEqual(selectors, {
      quote: {
        exact: "pages of Emerson’s Essays, here’s the",
        prefix: "o Emerson, 1841. Taken from the ",
        suffix: " opening passage. I read the oth"
      },
      position: { start: index.text.indexOf("pages of"), end: index.text.indexOf("pages of") + "pages of Emerson’s Essays, here’s the".length }
    })
    assert.equal(selectors.quote.prefix.length, 32)
    assert.equal(selectors.quote.suffix.length, 32)
  })

  test("drops leading and trailing whitespace from the selection", () => {
    const { document, root } = load()
    const index = new TextIndex(root)
    const range = rangeOver(document, index, " To be great is to be misunderstood. ")
    const selectors = describeSelection(index, range)
    assert.equal(selectors.quote.exact, "To be great is to be misunderstood.")
  })

  test("spans block boundaries, nested elements and code", () => {
    const { document, root } = load()
    const index = new TextIndex(root)
    const range = rangeOver(document, index, "explains everything. function priority(a, b) { return")
    const selectors = describeSelection(index, range)
    assert.equal(selectors.quote.exact, "explains everything. function priority(a, b) { return")
  })

  test("accepts a Selection and rejects collapsed or outside selections", () => {
    const { dom, document, root } = load()
    const index = new TextIndex(root)
    const selection = dom.window.getSelection()
    selection.removeAllRanges()
    selection.addRange(rangeOver(document, index, "Ralph Waldo Emerson"))
    assert.equal(describeSelection(index, selection).quote.exact, "Ralph Waldo Emerson")

    const collapsed = document.createRange()
    collapsed.setStart(root.querySelector("h2").firstChild, 2)
    collapsed.collapse(true)
    assert.equal(describeSelection(index, collapsed), null)

    const outside = document.createRange()
    outside.selectNodeContents(document.body)
    outside.setStart(document.body, 0)
    assert.equal(describeSelection(index, outside), null)
  })

  test("prefix and suffix are clipped at the edges of the article", () => {
    const text = "Short text here."
    assert.deepEqual(selectorsFor(text, 0, 5), {
      quote: { exact: "Short", prefix: "", suffix: " text here." },
      position: { start: 0, end: 5 }
    })
  })
})

describe("anchor", () => {
  const { document, root } = load()
  const index = new TextIndex(root)
  const stored = describeSelection(index, rangeOver(document, index, "sentiment they instil is of more value than any thought they may contain"))
  const highlight = { ...stored, content_version: "v1" }

  test("uses the position when the content version matches and the text agrees", () => {
    const found = anchor(index, highlight, "v1")
    assert.deepEqual(found, { ...stored.position, method: "position" })
  })

  test("falls back to the quote when the version differs or the position is stale", () => {
    assert.equal(anchor(index, highlight, "v2").method, "quote")
    const shifted = { ...highlight, position: { start: 0, end: stored.quote.exact.length } }
    const found = anchor(index, shifted, "v1")
    assert.equal(found.method, "quote")
    assert.equal(index.text.slice(found.start, found.end), stored.quote.exact)
  })

  test("re-anchors in a re-extracted article where text moved", () => {
    const { root: newRoot } = load("article-reextracted.html")
    const newIndex = new TextIndex(newRoot)
    const found = anchor(newIndex, { ...highlight, quote: { ...highlight.quote, exact: "it shall be the universal sense" } }, "v2")
    assert.equal(found.method, "quote")
    assert.equal(newIndex.text.slice(found.start, found.end), "it shall be the universal sense")
    assert.notEqual(found.start, highlight.position.start)
  })

  test("picks the occurrence whose context matches when the quote repeats", () => {
    const text = index.text
    const sentence = "Trust thyself: every heart vibrates to that iron string."
    const first = text.indexOf(sentence)
    const second = text.indexOf(sentence, first + 1)
    assert.ok(second > first)

    const secondSelectors = selectorsFor(text, second, second + sentence.length)
    assert.equal(anchor(index, secondSelectors).start, second)
    const firstSelectors = selectorsFor(text, first, first + sentence.length)
    assert.equal(anchor(index, firstSelectors).start, first)
  })

  test("finds a fuzzy match when words changed", () => {
    const { root: newRoot } = load("article-reextracted.html")
    const newIndex = new TextIndex(newRoot)
    const found = anchor(newIndex, highlight, "v2")
    assert.equal(found.method, "fuzzy")
    assert.equal(newIndex.text.slice(found.start, found.end), "sentiment they instill is of more value than any thought they may contain")
  })

  test("fuzzy-matches a typo fix without context", () => {
    const quote = { exact: "Whoso would be a man, must be a nonconformst.", prefix: "", suffix: "" }
    const position = { start: index.text.indexOf("Whoso would") - 40, end: 0 }
    const found = anchor(index, { quote, position })
    assert.equal(found.method, "fuzzy")
    assert.equal(index.text.slice(found.start, found.end), "Whoso would be a man, must be a nonconformist.")
  })

  describe("imported highlights (quote only, no context or position)", () => {
    const article = (html) => {
      const dom = new JSDOM(`<!doctype html><html><body><article>${html}</article></body></html>`)
      return new TextIndex(dom.window.document.querySelector("article"))
    }
    const anchorQuote = (index, exact) => {
      const found = anchor(index, { quote: { exact } })
      return found && { method: found.method, text: index.text.slice(found.start, found.end) }
    }

    test("matches a curly apostrophe against a straight one", () => {
      const index = article("<p>So easy to oversee. The founders can't enrich themselves without also enriching the investors. Why do founders</p>")
      assert.deepEqual(anchorQuote(index, "The founders can’t enrich themselves without also enriching the investors."), {
        method: "quote", text: "The founders can't enrich themselves without also enriching the investors."
      })
    })

    test("matches when spacing and dashes differ", () => {
      const index = article("<p>specific to New York—not unique to New York, but specific to New York—that make it</p>")
      assert.deepEqual(anchorQuote(index, "New York - not unique to New York, but specific to New York - that"), {
        method: "loose", text: "New York—not unique to New York, but specific to New York—that"
      })
    })

    test("matches across missing spaces between blocks and dropped quotation marks", () => {
      const index = article("<p>The value in figuring out the “Why?” behind things.</p><p>Use the Theory of Constraints.</p><p>When that gets you far.</p>")
      assert.equal(anchorQuote(index, "The value in figuring out the Why? behind things.").text, "The value in figuring out the “Why?” behind things.")
      assert.equal(anchorQuote(index, "Use the Theory of Constraints. When that gets you far.").text, "Use the Theory of Constraints.When that gets you far.")
    })

    test("fuzzy-matches a changed word from the quote's own ends", () => {
      const index = article("<p>Leading text. Optimizing is redesigning — it’s just keeping score while you’re at it: optimization can’t happen.</p>")
      assert.deepEqual(anchorQuote(index, "Optimizing is redesigning — it’s just keeping score while it’s at it."), {
        method: "fuzzy", text: "Optimizing is redesigning — it’s just keeping score while you’re at it"
      })
    })

    test("takes along all the punctuation the quote ends with", () => {
      const index = article("<p>of flora and fauna... things that took</p>")
      assert.deepEqual(anchorQuote(index, "of flora and fauna . . ."), { method: "loose", text: "of flora and fauna..." })
    })

    test("never matches inside a word", () => {
      assert.equal(anchorQuote(article("<p>The metadata was lost.</p>"), "Data"), null)
      assert.equal(anchorQuote(article("<p>He is an artist now.</p>"), "art is"), null)
    })

    test("matches letters outside the Basic Multilingual Plane", () => {
      const index = article("<p>Mathematical 𝐀𝐁𝐂𝐃 letters here.</p>")
      assert.equal(anchorQuote(index, "𝐀𝐁𝐂𝐃 Letters!").text, "𝐀𝐁𝐂𝐃 letters")
    })

    test("picks the repeated passage its context points to", () => {
      const index = article("<p>The cat sat. Later the cat sat again near here.</p>")
      const found = anchor(index, { quote: { exact: "the Cat sat", prefix: "Later ", suffix: " again" } })
      assert.deepEqual([found.method, found.start], ["loose", index.text.indexOf("the cat sat again")])
    })

    test("still orphans a passage that is not there", () => {
      const index = article("<p>Something went wrong. Wait a moment and try again.</p>")
      assert.equal(anchorQuote(index, "because you've entered some data into a form."), null)
    })
  })

  test("returns null when the passage is gone", () => {
    const { root: newRoot } = load("article-reextracted.html")
    const newIndex = new TextIndex(newRoot)
    const gone = describeSelection(index, rangeOver(document, index, "Whoso would be a man, must be a nonconformist."))
    assert.equal(anchor(newIndex, { ...gone, content_version: "v1" }, "v2"), null)
  })

  test("uses a bare position when there is no quote", () => {
    assert.deepEqual(anchor(index, { position: { start: 0, end: 3 } }), { start: 0, end: 3, method: "position" })
    assert.equal(anchor(index, { position: { start: 5, end: 2 } }), null)
    assert.equal(anchor(index, {}), null)
  })
})

describe("similarity", () => {
  test("is 1 for equal strings, high for near misses, low for unrelated text", () => {
    assert.equal(similarity("night", "night"), 1)
    assert.ok(similarity("priorities", "priorites") > 0.8)
    assert.ok(similarity("priorities", "elephants") < 0.3)
    assert.equal(similarity("a", "b"), 0)
  })
})

describe("paint and unpaint", () => {
  test("wraps the passage in marks without changing the text", () => {
    const { document, root } = load()
    const index = new TextIndex(root)
    const before = root.textContent
    const selectors = describeSelection(index, rangeOver(document, index, "pages of Emerson’s Essays, here’s the"))
    const marks = paint(index, selectors.position.start, selectors.position.end, { id: 7, color: "green", comment: true })

    assert.equal(marks.length, 3)
    assert.equal(marks.map((m) => m.textContent).join(""), "pages of Emerson’s Essays, here’s the")
    assert.ok(marks.every((m) => m.dataset.highlightId === "7" && m.dataset.color === "green" && m.dataset.comment === "true" && m.className === "th-highlight"))
    assert.equal(root.textContent, before)
    assert.equal(new TextIndex(root).text, index.text)

    assert.equal(unpaint(root, 7), 3)
    assert.equal(root.querySelectorAll("mark").length, 0)
    assert.equal(root.textContent, before)
  })

  test("skips whitespace-only pieces between blocks", () => {
    const { document, root } = load()
    const index = new TextIndex(root)
    const selectors = describeSelection(index, rangeOver(document, index, "misunderstood. Whoso"))
    const marks = paint(index, selectors.position.start, selectors.position.end, { id: "a" })
    assert.deepEqual(marks.map((m) => m.textContent), ["misunderstood.", "Whoso"])
  })
  test("marks a formula whole, from outside, when the passage touches it", () => {
    const dom = new JSDOM(`<article><p>so <math><msup><mi>a</mi><mn>2</mn></msup><mo>+</mo><msup><mi>b</mi><mn>2</mn></msup></math> holds</p></article>`)
    const root = dom.window.document.querySelector("article")
    const index = new TextIndex(root)
    const start = index.text.indexOf("2+b")
    const marks = paint(index, start, index.text.length, { id: 1 })

    assert.deepEqual(marks.map((m) => m.firstChild.nodeName), ["math", "#text"])
    assert.equal(root.querySelectorAll("math mark").length, 0)
    assert.equal(new TextIndex(root).text, index.text)
    assert.equal(unpaint(root, 1), 2)
    assert.equal(root.querySelector("p").firstElementChild.localName, "math")
  })
})

describe("Reader", () => {
  test("paints, re-anchors, reports orphans and keeps offsets stable", () => {
    const { document, root } = load()
    const reader = new Reader(root, { contentVersion: "v1" })
    const a = { id: 1, ...reader.describeSelection(rangeOver(document, reader.index, "original and not conventional")), content_version: "v1" }
    const b = { id: 2, ...reader.describeSelection(rangeOver(document, reader.index, "and not conventional. The soul always hears")), content_version: "v1", color: "blue" }
    const gone = { id: 3, quote: { exact: "This sentence was never here.", prefix: "", suffix: "" }, position: { start: 10, end: 39 }, content_version: "v0" }

    const results = reader.paintAll([a, b, gone])
    assert.equal(results.get("1").method, "position")
    assert.equal(results.get("2").method, "position")
    assert.deepEqual(results.get("3"), { orphaned: true })

    // Overlapping highlights nest; both are addressable and the text is intact.
    const painted = (id) => normalizeText(reader.marks(id).map((m) => m.textContent).join(""))
    assert.equal(painted(1), "original and not conventional")
    assert.equal(painted(2), "and not conventional. The soul always hears")
    assert.equal(normalizeText(root.textContent), reader.text)

    // Describing a selection after painting gives the same offsets as before.
    const again = reader.describeSelection(rangeOver(document, reader.index, "original and not conventional"))
    assert.deepEqual(again.position, a.position)

    reader.remove(2)
    assert.equal(reader.marks(2).length, 0)
    assert.equal(painted(1), "original and not conventional")
    assert.equal(reader.results.has("2"), false)

    const range = reader.rangeFor(a.position)
    assert.equal(normalizeText(range.toString()), "original and not conventional")
  })

  test("repainting a highlight replaces its marks", () => {
    const { document, root } = load()
    const reader = new Reader(root)
    const h = { id: "x", ...reader.describeSelection(rangeOver(document, reader.index, "To be great is to be misunderstood.")) }
    reader.paint(h)
    reader.paint({ ...h, color: "pink" })
    const marks = reader.marks("x")
    assert.equal(marks.length, 1)
    assert.equal(marks[0].dataset.color, "pink")
  })

  test("reports taps on a highlight", () => {
    const { dom, document, root } = load()
    const taps = []
    const reader = new Reader(root, { onHighlightTap: (id, { mark }) => taps.push([id, mark.textContent]) })
    reader.paint({ id: 9, ...reader.describeSelection(rangeOver(document, reader.index, "Ralph Waldo Emerson")) })
    reader.marks(9)[0].dispatchEvent(new dom.window.MouseEvent("click", { bubbles: true }))
    root.querySelector("h2").dispatchEvent(new dom.window.MouseEvent("click", { bubbles: true }))
    assert.deepEqual(taps, [["9", "Ralph Waldo Emerson"]])
    reader.destroy()
    reader.marks(9)[0].dispatchEvent(new dom.window.MouseEvent("click", { bubbles: true }))
    assert.equal(taps.length, 1)
  })

  test("describes the paragraph or list item around a node, whole", () => {
    const { root } = load()
    const reader = new Reader(root)
    const trust = [...root.querySelectorAll("p")].find((p) => p.textContent.startsWith("Trust thyself"))
    const paragraph = reader.describeParagraph(trust.firstChild)
    assert.equal(paragraph.quote.exact, normalizeText(trust.textContent))
    assert.equal(reader.text.slice(paragraph.position.start, paragraph.position.end), paragraph.quote.exact)

    const item = reader.describeParagraph(root.querySelector("li strong"))
    assert.equal(item.quote.exact, "Whoso would be a man, must be a nonconformist.")
    assert.ok(reader.describeParagraph(root.querySelector("blockquote p")), "a quoted paragraph counts")
  })

  test("a list item is its own text, without the list nested under it", () => {
    const dom = new JSDOM(`<!doctype html><body><article id="article"><ul><li>Point A<ul><li>sub 1</li><li>sub 2</li></ul></li></ul></article>`)
    const root = dom.window.document.getElementById("article")
    const reader = new Reader(root)
    assert.equal(reader.describeParagraph(root.querySelector("li")).quote.exact, "Point A")
    assert.equal(reader.describeParagraph(root.querySelector("li li")).quote.exact, "sub 1")
  })

  test("leaves headings, captions and code alone", () => {
    const { root } = load()
    const reader = new Reader(root)
    for (const selector of ["h2", "figcaption", "pre code"]) {
      assert.equal(reader.describeParagraph(root.querySelector(selector)), null, selector)
    }
    assert.equal(reader.describeParagraph(null), null)
  })

  test("a second tap on the same paragraph, soon and close by, is a double tap", () => {
    const { dom, root } = load()
    const reader = new Reader(root)
    const [first, second] = root.querySelectorAll("li")
    const tap = (target, x, y) => ({ target, clientX: x, clientY: y })
    assert.equal(reader.doubleTap(tap(first, 10, 10), 0), null, "one tap is not")
    assert.equal(reader.doubleTap(tap(first, 14, 12), 250).quote.exact, "To be great is to be misunderstood.")
    assert.equal(reader.doubleTap(tap(first, 14, 12), 400), null, "a third tap starts over")

    assert.equal(reader.doubleTap(tap(first, 10, 10), 1000), null)
    assert.equal(reader.doubleTap(tap(first, 10, 10), 1500), null, "too slow")
    assert.equal(reader.doubleTap(tap(first, 80, 10), 1600), null, "too far")
    assert.equal(reader.doubleTap(tap(second, 80, 10), 1700), null, "another paragraph")
    assert.equal(reader.doubleTap(tap(root.querySelector("h2"), 0, 0), 1800), null)
    assert.equal(reader.doubleTap(tap(root.querySelector("h2"), 0, 0), 1900), null, "not on a heading")
    void dom
  })

  test("visiblePosition is null where the browser cannot hit-test text", () => {
    const { root } = load()
    const reader = new Reader(root)
    assert.equal(reader.visiblePosition(), null)
  })
})
