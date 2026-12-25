import { Controller } from "@hotwired/stimulus"
import { request } from "request"

// The tag, move, edit and report dialogs are shared by every article menu;
// a menu item points them at its article through action params.
export default class extends Controller {
  static targets = ["tagForm", "tagList", "tagInput", "moveForm", "folderList", "newFolder", "editForm", "editTitle", "editUrl", "editExcerpt", "editErrors", "reportForm"]

  tag(event) {
    this.tagFormTarget.action = event.params.url
    this.renderTags(event.params.tags)
    this.tagInputTarget.value = ""
    this.show(this.tagFormTarget)
  }

  async removeTag(event) {
    const chip = event.currentTarget.closest("[data-tag-url]")
    const response = await request(chip.dataset.tagUrl, { method: "DELETE", accept: "text/vnd.turbo-stream.html" })
    if (!response.ok) return
    this.dispatch("untagged", { target: chip.closest("dialog") })
    chip.remove()
  }

  move(event) {
    this.moveFormTarget.action = event.params.url
    const current = String(event.params.folder ?? "")
    this.folderRadios.forEach((radio) => (radio.checked = radio.value === current))
    this.newFolderTarget.value = ""
    this.show(this.moveFormTarget)
    if (this.folderRadios.length > 1) this.folderRadios.find((radio) => radio.checked)?.focus()
  }

  // A typed name and a picked folder are one choice: each clears the other.
  folderNamed() {
    if (this.newFolderTarget.value) this.folderRadios.forEach((radio) => (radio.checked = false))
  }

  folderChosen() {
    this.newFolderTarget.value = ""
  }

  get folderRadios() {
    return [...this.folderListTarget.querySelectorAll("input[type=radio]")]
  }

  edit(event) {
    this.editFormTarget.action = event.params.url
    this.editTitleTarget.value = event.params.title || ""
    this.editUrlTarget.value = event.params.link || ""
    this.editExcerptTarget.value = event.params.excerpt || ""
    this.editErrorsTarget.textContent = ""
    this.show(this.editFormTarget)
  }

  report(event) {
    this.reportFormTarget.action = event.params.url
    this.reportFormTarget.reset()
    document.getElementById("report_errors").textContent = ""
    this.show(this.reportFormTarget)
    this.reportFormTarget.querySelector("input[type=radio]").focus()
  }

  show(form) {
    document.querySelectorAll("[popover]:popover-open").forEach((p) => p.hidePopover())
    const dialog = form.closest("dialog")
    if (!dialog.open) dialog.showModal()
    dialog.querySelector("input:not([type=hidden]):not([type=radio]), textarea")?.focus()
  }

  renderTags(tags) {
    this.tagListTarget.replaceChildren(
      ...tags.map((tag) => {
        const chip = document.createElement("span")
        chip.className = "inline-flex items-center gap-1 rounded-md bg-surface border border-line px-2 py-0.5 text-sm"
        chip.dataset.tagUrl = tag.url
        chip.append(`#${tag.name}`)
        const remove = document.createElement("button")
        remove.type = "button"
        remove.className = "text-muted hover:text-ink cursor-pointer"
        remove.setAttribute("aria-label", `Remove ${tag.name}`)
        remove.textContent = "×"
        remove.dataset.action = "article-actions#removeTag"
        chip.append(remove)
        return chip
      })
    )
  }
}
