import { Controller } from "@hotwired/stimulus"

// Global keys: ⌘K and / open the command palette, ? shows the cheat sheet.
// List and reader keys live in their own controllers.
export default class extends Controller {
  keydown(event) {
    if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "k") {
      event.preventDefault()
      this.openPalette()
      return
    }
    if (event.metaKey || event.ctrlKey || event.altKey || typing(event)) return

    if (event.key === "/") {
      event.preventDefault()
      this.openPalette()
    } else if (event.key === "?") {
      event.preventDefault()
      this.openDialog("shortcuts_dialog")
    }
  }

  open() {
    this.openDialog("shortcuts_dialog")
  }

  openPalette() {
    const dialog = document.getElementById("command_palette")
    this.application.getControllerForElementAndIdentifier(dialog, "palette")?.show()
  }

  openDialog(id) {
    document.querySelectorAll("[popover]:popover-open").forEach((p) => p.hidePopover())
    document.querySelectorAll("dialog[open]").forEach((d) => d.close())
    const dialog = document.getElementById(id)
    dialog?.showModal()
    dialog?.querySelector("[autofocus], input:not([type=hidden])")?.focus()
  }
}

export function typing(event) {
  const target = event.target
  if (document.querySelector("dialog[open]")) return true
  return target.closest?.("input, textarea, select, [contenteditable=true]")
}
