import { Controller } from "@hotwired/stimulus"

// The share-a-highlight dialog: previews the card the server renders for
// a highlight (size, theme, with or without the note), copies it to the
// clipboard or downloads it. Opened from anywhere with
//   window.dispatchEvent(new CustomEvent("card:open", { detail: { id, note } }))
export default class extends Controller {
  static targets = ["preview", "frame", "size", "theme", "noteToggle", "noteField", "copy"]

  connect() {
    this.size = "square"
    this.theme = document.documentElement.dataset.theme === "dark" || document.documentElement.dataset.theme === "black" ? "ink" : "paper"
    this.note = true
  }

  show(event) {
    const { id, note } = event.detail
    this.id = id
    this.hasNote = Boolean(note)
    this.noteFieldTarget.classList.toggle("hidden", !this.hasNote)
    this.noteToggleTarget.checked = true
    this.note = true
    document.querySelectorAll("[popover]:popover-open").forEach((p) => p.hidePopover())
    this.render()
    if (!this.element.open) this.element.showModal()
  }

  pickSize(event) {
    this.size = event.params.size
    this.render()
  }

  pickTheme(event) {
    this.theme = event.params.theme
    this.render()
  }

  toggleNote(event) {
    this.note = event.target.checked
    this.render()
  }

  url({ download = false } = {}) {
    const params = new URLSearchParams({ size: this.size, theme: this.theme })
    if (this.hasNote && !this.note) params.set("note", "0")
    if (download) params.set("download", "1")
    return `/highlights/${this.id}/card.png?${params}`
  }

  render() {
    this.sizeTargets.forEach((b) => b.setAttribute("aria-pressed", b.dataset.cardSizeParam === this.size))
    this.themeTargets.forEach((b) => b.setAttribute("aria-pressed", b.dataset.cardThemeParam === this.theme))
    this.frameTarget.dataset.size = this.size
    this.previewTarget.classList.add("opacity-40")
    this.previewTarget.onload = () => this.previewTarget.classList.remove("opacity-40")
    this.previewTarget.src = this.url()
  }

  download() {
    const link = document.createElement("a")
    link.href = this.url({ download: true })
    link.download = ""
    link.click()
  }

  async copy() {
    const button = this.copyTarget
    const label = button.textContent
    try {
      const blob = await (await fetch(this.url())).blob()
      await navigator.clipboard.write([new ClipboardItem({ "image/png": blob })])
      button.textContent = "Copied"
    } catch {
      button.textContent = "Use Download"
    }
    setTimeout(() => (button.textContent = label), 1500)
  }
}
