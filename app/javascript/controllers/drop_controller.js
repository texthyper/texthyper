import { Controller } from "@hotwired/stimulus"

export const ARTICLES = "application/x-texthyper-articles"

// A place to drop articles dragged from a list (list_controller): posts
// them to the bulk endpoint with this element's fields. With a prompt, it
// asks for a folder name first and the drop makes that folder.
export default class extends Controller {
  static values = { url: String, fields: Object, prompt: String }

  over(event) {
    if (!event.dataTransfer.types.includes(ARTICLES)) return
    event.preventDefault()
    event.dataTransfer.dropEffect = "move"
    this.element.dataset.dropping = "true"
  }

  leave(event) {
    if (!this.element.contains(event.relatedTarget)) delete this.element.dataset.dropping
  }

  drop(event) {
    event.preventDefault()
    delete this.element.dataset.dropping
    delete document.documentElement.dataset.dragging
    const fields = { ...this.fieldsValue }
    if (this.hasPromptValue) {
      fields.folder_name = prompt(this.promptValue)?.trim()
      if (!fields.folder_name) return
    }

    const form = document.createElement("form")
    form.method = "post"
    form.action = this.urlValue
    form.hidden = true
    const add = (name, value) => form.append(Object.assign(document.createElement("input"), { type: "hidden", name, value }))
    add("authenticity_token", document.querySelector("meta[name=csrf-token]")?.content ?? "")
    Object.entries(fields).forEach(([name, value]) => add(name, value))
    JSON.parse(event.dataTransfer.getData(ARTICLES)).forEach((id) => add("ids[]", id))
    document.body.append(form)
    form.requestSubmit()
  }
}
