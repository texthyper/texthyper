import { Controller } from "@hotwired/stimulus"
import { Reader } from "reader"
import { request } from "request"
import { typing } from "controllers/shortcuts_controller"

// The reading page: paints highlights through reader/reader.js, turns
// selections into highlights and comments, saves reading progress, and
// applies the text settings.
export default class extends Controller {
  static targets = ["article", "body", "data", "notes", "notesList", "notesEmpty", "notesCount", "notesButton", "noteTemplate",
    "selectionToolbar", "highlightPopover", "footnotePopover", "commentField", "swatch", "progressBar", "fontOption", "widthOption", "back"]
  static values = {
    contentVersion: String, highlightsUrl: String, highlightUrlTemplate: String, progressUrl: String, appearanceUrl: String,
    position: Number, focus: String, back: String
  }

  connect() {
    this.highlights = new Map(JSON.parse(this.dataTarget.textContent || "[]").map((h) => [String(h.id), h]))
    this.keydown = this.keydown.bind(this)
    this.scrolled = this.scrolled.bind(this)
    this.lastScrollY = window.scrollY
    this.documentClick = this.documentClick.bind(this)
    this.footnoteClick = this.footnoteClick.bind(this)
    this.leave = this.leave.bind(this)
    this.selectionCleared = this.selectionCleared.bind(this)
    document.addEventListener("keydown", this.keydown)
    document.addEventListener("click", this.documentClick)
    document.addEventListener("selectionchange", this.selectionCleared)
    document.addEventListener("turbo:before-visit", this.leave)
    window.addEventListener("pagehide", this.leave)
    window.addEventListener("scroll", this.scrolled, { passive: true })

    if (!this.hasBodyTarget) return
    this.bodyTarget.addEventListener("click", this.footnoteClick)
    this.reader = new Reader(this.bodyTarget, {
      contentVersion: this.contentVersionValue,
      onHighlightTap: (id, { event }) => this.openPopover(id, event)
    })
    this.repaint()
    requestAnimationFrame(() => this.restorePosition())
  }

  disconnect() {
    document.removeEventListener("keydown", this.keydown)
    document.removeEventListener("click", this.documentClick)
    document.removeEventListener("selectionchange", this.selectionCleared)
    document.removeEventListener("turbo:before-visit", this.leave)
    window.removeEventListener("pagehide", this.leave)
    window.removeEventListener("scroll", this.scrolled)
    if (this.hasBodyTarget) this.bodyTarget.removeEventListener("click", this.footnoteClick)
    this.reader?.destroy()
  }

  // Highlights

  repaint() {
    const results = this.reader.paintAll([...this.highlights.values()])
    for (const [id, result] of results) {
      const note = this.noteFor(id)
      if (!note) continue
      if (result.orphaned) note.dataset.orphaned = "true"
      else delete note.dataset.orphaned
    }
  }

  restorePosition() {
    this.settleChromeUntil = performance.now() + 600 // the jump below is not reading
    if (this.focusValue) {
      this.reader.scrollTo(this.focusValue)
      this.openNotes()
      return
    }
    if (this.positionValue > 0) this.reader.scrollToPosition(this.positionValue)
  }

  selectionChanged() {
    clearTimeout(this.selectionTimer)
    this.selectionTimer = setTimeout(() => {
      const selection = document.getSelection()
      const selectors = this.reader.describeSelection(selection)
      if (!selectors) return this.hideSelectionToolbar()
      this.pendingSelectors = selectors
      const rect = selection.getRangeAt(0).getBoundingClientRect()
      this.show(this.selectionToolbarTarget, rect, "above")
    }, 10)
  }

  // Showing waits for mouseup or keyup, so the toolbar doesn't chase a drag;
  // hiding happens however the selection goes away.
  selectionCleared() {
    if (!this.pendingSelectors || this.reader.describeSelection(document.getSelection())) return
    this.hideSelectionToolbar()
  }

  // Keeps a click on the toolbar from clearing the selection it acts on.
  keepSelection(event) {
    event.preventDefault()
  }

  hideSelectionToolbar() {
    this.selectionToolbarTarget.classList.add("hidden")
    this.pendingSelectors = null
  }

  async highlight() {
    const highlight = await this.createHighlight()
    if (highlight) document.getSelection()?.removeAllRanges()
  }

  async comment() {
    const highlight = await this.createHighlight()
    if (!highlight) return
    document.getSelection()?.removeAllRanges()
    this.openPopover(String(highlight.id))
    this.commentFieldTarget.focus()
  }

  async createHighlight(color = "yellow") {
    const selectors = this.pendingSelectors
    if (!selectors) return null
    this.hideSelectionToolbar()
    const { ok, data } = await request(this.highlightsUrlValue, {
      method: "POST",
      body: { highlight: { ...selectors, content_version: this.contentVersionValue, color } }
    })
    if (!ok) return null
    this.highlights.set(String(data.id), data)
    this.reader.paint(data)
    this.addNote(data)
    return data
  }

  openPopover(id, event) {
    const highlight = this.highlights.get(String(id))
    if (!highlight) return
    this.activeId = String(id)
    document.querySelectorAll(".th-highlight.is-active").forEach((m) => m.classList.remove("is-active"))
    this.reader.marks(id).forEach((m) => m.classList.add("is-active"))
    this.commentFieldTarget.value = highlight.comment || ""
    this.swatchTargets.forEach((s) => s.classList.toggle("border-ink", s.dataset.readerColorParam === highlight.color))
    const rect = this.reader.boundingRect(id) || (event && { left: event.clientX, right: event.clientX, top: event.clientY, bottom: event.clientY })
    this.show(this.highlightPopoverTarget, rect, "below")
    this.hideSelectionToolbar()
  }

  // Opens the share dialog (shared/_card_dialog) for the active highlight.
  shareCard() {
    const highlight = this.highlights.get(this.activeId)
    if (!highlight) return
    this.closePopover()
    window.dispatchEvent(new CustomEvent("card:open", { detail: { id: highlight.id, note: Boolean(highlight.comment) } }))
  }

  closePopover() {
    this.highlightPopoverTarget.classList.add("hidden")
    document.querySelectorAll(".th-highlight.is-active").forEach((m) => m.classList.remove("is-active"))
    this.activeId = null
  }

  async recolor(event) {
    await this.updateHighlight({ color: event.params.color })
  }

  async saveComment() {
    await this.updateHighlight({ comment: this.commentFieldTarget.value })
    this.closePopover()
  }

  commentKeydown(event) {
    if ((event.metaKey || event.ctrlKey) && event.key === "Enter") this.saveComment()
    if (event.key === "Escape") { event.stopPropagation(); this.closePopover() }
  }

  async updateHighlight(changes) {
    const id = this.activeId
    if (!id) return
    const { ok, data } = await request(this.highlightUrl(id), { method: "PATCH", body: { highlight: changes } })
    if (!ok) return
    this.highlights.set(id, data)
    this.reader.paint(data)
    this.updateNote(data)
    if (changes.color) this.swatchTargets.forEach((s) => s.classList.toggle("border-ink", s.dataset.readerColorParam === data.color))
  }

  async deleteHighlight() {
    const id = this.activeId
    if (!id) return
    const { ok } = await request(this.highlightUrl(id), { method: "DELETE" })
    if (!ok) return
    this.reader.remove(id)
    this.highlights.delete(id)
    this.noteFor(id)?.remove()
    this.updateNotesCount()
    this.closePopover()
  }

  highlightUrl(id) {
    return this.highlightUrlTemplateValue.replace(/0$/, id)
  }

  // Notes panel

  toggleNotes() {
    const open = this.notesTarget.classList.toggle("hidden")
    this.notesButtonTarget.setAttribute("aria-pressed", String(!open))
  }

  openNotes() {
    this.notesTarget.classList.remove("hidden")
    this.notesButtonTarget.setAttribute("aria-pressed", "true")
  }

  jumpTo(event) {
    const id = event.currentTarget.dataset.highlightId
    if (this.reader.marks(id).length === 0) return
    this.reader.scrollTo(id)
    setTimeout(() => this.openPopover(id), 300)
  }

  noteFor(id) {
    return this.notesListTarget.querySelector(`[data-highlight-id="${id}"]`)
  }

  addNote(highlight) {
    const note = this.noteTemplateTarget.content.firstElementChild.cloneNode(true)
    note.dataset.highlightId = highlight.id
    this.notesListTarget.prepend(note)
    this.fillNote(note, highlight)
    this.updateNotesCount()
  }

  updateNote(highlight) {
    const note = this.noteFor(highlight.id)
    if (note) this.fillNote(note, highlight)
  }

  fillNote(note, highlight) {
    note.querySelector("[data-note=quote]").textContent = highlight.quote.exact
    note.querySelector("[data-note=quote]").style.borderColor = `var(--th-${highlight.color})`
    note.querySelector("[data-note=comment]").textContent = highlight.comment || ""
    note.querySelector("[data-note=time]").textContent = "now"
  }

  updateNotesCount() {
    const count = this.highlights.size
    this.notesEmptyTarget.classList.toggle("hidden", count > 0)
    if (this.hasNotesCountTarget) {
      this.notesCountTarget.textContent = count
      this.notesCountTarget.classList.toggle("hidden", count === 0)
    }
  }

  // Progress

  scrolled() {
    const max = document.documentElement.scrollHeight - window.innerHeight
    const fraction = max <= 0 ? 1 : Math.min(1, window.scrollY / max)
    this.progressBarTarget.style.width = `${Math.round(fraction * 100)}%`
    this.fraction = fraction
    this.toggleChrome()
    clearTimeout(this.progressTimer)
    this.progressTimer = setTimeout(() => this.saveProgress(), 1500)
  }

  // The chrome hides while reading down and returns on any scroll up, at
  // the top, or at the end.
  toggleChrome() {
    const y = window.scrollY
    const delta = y - (this.lastScrollY ?? y)
    this.lastScrollY = y
    if (performance.now() < (this.settleChromeUntil ?? 0)) return
    const atEdge = y < 80 || this.fraction >= 0.995
    if (atEdge || delta < -4) this.element.dataset.chrome = ""
    else if (delta > 4 && !this.hasOpenPopover()) this.element.dataset.chrome = "hidden"
  }

  hasOpenPopover() {
    return this.element.querySelector(":popover-open") || !this.notesTarget.classList.contains("hidden")
  }

  saveProgress({ keepalive = false } = {}) {
    if (this.fraction === undefined || !this.reader) return
    const position = this.reader.visiblePosition()
    const body = JSON.stringify({ fraction: this.fraction, position })
    fetch(this.progressUrlValue, {
      method: "PATCH", keepalive, credentials: "same-origin", body,
      headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content }
    }).catch(() => {})
  }

  leave() {
    clearTimeout(this.progressTimer)
    this.saveProgress({ keepalive: true })
  }

  // Text settings

  setFont(event) {
    this.articleTarget.dataset.font = event.params.font
    this.fontOptionTargets.forEach((b) => this.mark(b, b.dataset.readerFontParam === event.params.font))
    this.savePreferences({ font: event.params.font })
  }

  smaller() { this.resize(-1) }
  larger() { this.resize(1) }

  resize(delta) {
    const size = Math.max(1, Math.min(7, Number(this.articleTarget.dataset.size) + delta))
    this.articleTarget.dataset.size = size
    this.savePreferences({ font_size: size })
  }

  setWidth(event) {
    this.articleTarget.dataset.width = event.params.width
    this.widthOptionTargets.forEach((b) => this.mark(b, Number(b.dataset.readerWidthParam) === event.params.width))
    this.savePreferences({ width: event.params.width })
  }

  toggleJustify(event) {
    this.articleTarget.dataset.justify = event.target.checked
    this.savePreferences({ justify: event.target.checked })
  }

  mark(button, on) {
    button.setAttribute("aria-pressed", String(on))
  }

  savePreferences(changes) {
    request(this.appearanceUrlValue, { method: "PATCH", body: { appearance: changes } })
  }

  // Keys and dismissal

  keydown(event) {
    if (event.key === "Escape") {
      if (this.hasFootnotePopoverTarget && !this.footnotePopoverTarget.classList.contains("hidden")) return this.footnotePopoverTarget.classList.add("hidden")
      if (!this.highlightPopoverTarget.classList.contains("hidden")) return this.closePopover()
      if (!this.selectionToolbarTarget.classList.contains("hidden")) return this.hideSelectionToolbar()
      if (document.querySelector("dialog[open], [popover]:popover-open")) return
      return window.Turbo.visit(this.backValue)
    }
    if (event.metaKey || event.ctrlKey || event.altKey || typing(event)) return

    switch (event.key) {
      case "n": event.preventDefault(); this.toggleNotes(); break
      case "h": if (this.pendingSelectors) { event.preventDefault(); this.highlight() } break
      case "l": case "a": case "t": case "m": case "e": case "d":
        event.preventDefault()
        this.element.querySelector(`[data-key="${event.key}"]`)?.click()
        break
    }
  }

  documentClick(event) {
    if (this.hasFootnotePopoverTarget && !this.footnotePopoverTarget.classList.contains("hidden") && !this.footnotePopoverTarget.contains(event.target) && !event.target.closest?.("a[data-footnote]")) {
      this.footnotePopoverTarget.classList.add("hidden")
    }
    if (this.highlightPopoverTarget.classList.contains("hidden")) return
    if (this.highlightPopoverTarget.contains(event.target) || event.target.closest?.(".th-highlight, [data-highlight-id]")) return
    this.closePopover()
  }

  // Footnotes: a link to an id inside the article opens its target in a
  // popover under the link (back-links inside the note are dropped); a
  // link to a long section scrolls there instead.
  footnoteClick(event) {
    const link = event.target.closest?.("a[data-footnote], a[href^='#th-']")
    if (!link || !this.hasFootnotePopoverTarget) return
    const target = this.bodyTarget.querySelector(`[id="${CSS.escape(link.getAttribute("href").slice(1))}"]`)
    if (!target) return
    event.preventDefault()
    const content = this.footnoteContent(target)
    if (!content || content.textContent.trim().length > 1200) {
      target.scrollIntoView({ behavior: "smooth", block: "start" })
      return
    }
    this.footnotePopoverTarget.replaceChildren(content)
    this.show(this.footnotePopoverTarget, link.getBoundingClientRect(), "below")
  }

  // The note a footnote link points at, as a detached element: the block
  // that carries the id, or, for an inline anchor like PG's
  // "[<a name=f1n>1</a>] text…", the run of nodes that follows it up to
  // the next anchor or a blank line.
  footnoteContent(target) {
    const isBlock = (node) => /^(LI|P|DIV|SECTION|ASIDE|DD|BLOCKQUOTE|TD)$/.test(node.tagName)
    let copy
    if (isBlock(target) && target.textContent.trim().length > 2) {
      copy = target.cloneNode(true)
    } else if (/^h[1-6]$/i.test(target.tagName)) {
      return null
    } else {
      copy = document.createElement("div")
      let node = target.nextSibling
      let breaks = 0
      while (node) {
        if (node.nodeType === 1 && (node.id?.startsWith("th-") || isBlock(node))) break
        if (node.nodeType === 1 && node.tagName === "BR") {
          if (++breaks >= 2) break
        } else if (node.nodeType !== 1 || node.tagName !== "BR") {
          breaks = 0
        }
        copy.appendChild(node.cloneNode(true))
        node = node.nextSibling
      }
      if (copy.textContent.trim().length < 2) {
        const block = target.closest("li, p, div, section, aside, dd")
        copy = block && block !== this.bodyTarget ? block.cloneNode(true) : null
      }
    }
    if (!copy) return null
    copy.querySelectorAll("a[data-footnote], a[href^='#th-']").forEach((a) => { if (/^[\s\d↩↑↩︎⤴^\[\]]*$/.test(a.textContent) || a.closest("sup")) a.remove() })
    copy.querySelectorAll("[id]").forEach((n) => n.removeAttribute("id"))
    if (copy.firstChild?.nodeType === 3) copy.firstChild.textContent = copy.firstChild.textContent.replace(/^\s*[\]\).:]\s*/, "")
    while (copy.firstChild?.nodeType === 1 && copy.firstChild.tagName === "BR") copy.firstChild.remove()
    while (copy.lastChild?.nodeType === 1 && copy.lastChild.tagName === "BR") copy.lastChild.remove()
    if (copy.lastChild?.nodeType === 3) copy.lastChild.textContent = copy.lastChild.textContent.replace(/\s*\[\s*$/, "")
    while (copy.lastChild?.nodeType === 1 && copy.lastChild.tagName === "BR") copy.lastChild.remove()
    return copy
  }

  show(element, rect, side) {
    element.classList.remove("hidden")
    const width = element.offsetWidth
    const height = element.offsetHeight
    let left = rect.left + (rect.right - rect.left) / 2 - width / 2
    left = Math.max(8, Math.min(left, window.innerWidth - width - 8))
    let top = side === "above" ? rect.top - height - 8 : rect.bottom + 8
    if (top < 56) top = rect.bottom + 8
    if (top + height > window.innerHeight - 8) top = Math.max(56, rect.top - height - 8)
    element.style.left = `${left}px`
    element.style.top = `${top}px`
  }
}
