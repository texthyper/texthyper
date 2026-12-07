import { Controller } from "@hotwired/stimulus"

// A button that opens a <dialog> elsewhere on the page by id.
export default class extends Controller {
  static values = { id: String }

  open(event) {
    event.preventDefault()
    const dialog = document.getElementById(this.idValue)
    if (!dialog) return
    document.querySelectorAll("[popover]:popover-open").forEach((p) => p.hidePopover())
    dialog.showModal()
    dialog.querySelector("[autofocus], input:not([type=hidden])")?.focus()
  }
}
