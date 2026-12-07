import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// The command palette (⌘K): one input that searches articles, saves a
// pasted URL, jumps to a list, or runs a command. Static items are
// rendered by the server and filtered here; article matches come from
// /search.json while typing.
export default class extends Controller {
  static targets = ["input", "results", "item", "empty", "form", "url"]
  static values = { searchUrl: String, createUrl: String }

  connect() {
    if (!this.hasResultsTarget) return // the body-level instance only relays open()
    this.articleGroup = document.createElement("div")
    this.articleGroup.dataset.paletteGroup = "Articles"
    this.resultsTarget.prepend(this.articleGroup)
    this.saveGroup = document.createElement("div")
    this.saveGroup.dataset.paletteGroup = "Save"
    this.resultsTarget.prepend(this.saveGroup)
    this.render()
  }

  // Opened from any button with data-action="palette#open"; the dialog is
  // the controller's element, found through the document.
  open(event) {
    const dialog = document.getElementById("command_palette")
    if (!dialog) return
    const controller = this.application.getControllerForElementAndIdentifier(dialog, "palette")
    controller.show(event?.params?.mode)
  }

  show(mode) {
    document.querySelectorAll("[popover]:popover-open").forEach((p) => p.hidePopover())
    document.querySelectorAll("dialog[open]").forEach((d) => d.close())
    this.element.showModal()
    this.inputTarget.value = ""
    this.inputTarget.placeholder = mode === "add" ? "Paste a link to save…" : "Search, paste a link, or type a command…"
    this.inputTarget.focus()
    this.render()
  }

  close() {
    this.element.close()
  }

  closed() {
    this.inputTarget.value = ""
    document.getElementById("add_link_errors").textContent = ""
    this.render()
  }

  changed() {
    this.render()
    clearTimeout(this.searchTimer)
    const query = this.query
    if (query.length < 2 || this.isUrl(query)) return this.showArticles([])
    this.searchTimer = setTimeout(() => this.search(query), 150)
  }

  async search(query) {
    const url = new URL(this.searchUrlValue, location.origin)
    url.searchParams.set("q", query)
    const response = await fetch(url, { headers: { Accept: "application/json" } })
    if (!response.ok || query !== this.query) return
    const { articles } = await response.json()
    this.showArticles(articles)
  }

  showArticles(articles) {
    this.articleGroup.replaceChildren(...articles.map((article) => {
      const link = document.createElement("a")
      link.href = article.path
      link.className = "palette-item"
      link.dataset.paletteTarget = "item"
      link.dataset.keywords = "*"
      link.innerHTML = `<span class="favicon-fallback">${escape(article.domain.replace(/^www\./, "").slice(0, 1))}</span>
        <span class="truncate">${escape(article.title)}</span><span class="ml-auto text-muted text-xs shrink-0">${escape(article.domain)}</span>`
      return link
    }))
    this.render()
  }

  render() {
    const query = this.query.toLowerCase()
    const url = this.isUrl(this.query)
    this.saveGroup.replaceChildren()
    if (url) {
      const button = document.createElement("button")
      button.type = "button"
      button.className = "palette-item"
      button.dataset.paletteTarget = "item"
      button.dataset.keywords = "*"
      button.dataset.action = "palette#save"
      button.innerHTML = `<span class="text-accent">+</span> <span class="truncate">Save <span class="text-muted">${escape(this.query)}</span></span>`
      this.saveGroup.append(button)
    }

    let visible = 0
    this.itemTargets.forEach((item) => {
      const keywords = item.dataset.keywords || ""
      const text = `${keywords} ${item.textContent}`.toLowerCase()
      const matches = !url && (keywords === "*" || query === "" || text.includes(query))
      item.hidden = !(matches || (url && item.closest("[data-palette-group]") === this.saveGroup))
      if (!item.hidden) visible++
    })
    this.resultsTarget.querySelectorAll("[data-palette-group]").forEach((group) => {
      const any = [...group.querySelectorAll("[data-palette-target=item]")].some((item) => !item.hidden)
      group.hidden = !any
      group.classList.toggle("palette-group", any)
    })
    this.emptyTarget.classList.toggle("hidden", visible > 0)
    this.activate(0)
  }

  keydown(event) {
    const items = this.visibleItems
    if (event.key === "ArrowDown") { event.preventDefault(); this.activate(Math.min(this.index + 1, items.length - 1)) }
    else if (event.key === "ArrowUp") { event.preventDefault(); this.activate(Math.max(this.index - 1, 0)) }
    else if (event.key === "Enter") {
      event.preventDefault()
      const item = items[this.index]
      if (item) item.click()
      else if (this.query && !this.isUrl(this.query)) Turbo.visit(`/search?q=${encodeURIComponent(this.query)}`)
    }
  }

  activate(index) {
    this.index = index
    this.visibleItems.forEach((item, i) => {
      item.setAttribute("aria-selected", String(i === index))
      if (i === index) item.scrollIntoView({ block: "nearest" })
    })
  }

  save() {
    this.urlTarget.value = this.query
    this.formTarget.requestSubmit()
  }

  submitted(event) {
    if (!event.detail.success) {
      document.getElementById("add_link_errors").classList.remove("hidden")
      return
    }
    this.close()
    Turbo.visit("/", { action: "replace" })
  }

  get query() { return this.inputTarget.value.trim() }
  get visibleItems() { return this.itemTargets.filter((item) => !item.hidden) }
  isUrl(text) { return /^(https?:\/\/|www\.)\S+\.\S+/i.test(text) }
}

function escape(text) {
  return String(text ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c])
}
