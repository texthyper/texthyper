import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// A <dialog>: closes on backdrop click, on Cancel, and after a
// successful Turbo form submission (reloading the page when asked, for
// pages that have no row to replace).
export default class extends Controller {
  static values = { reload: Boolean }

  open() {
    if (!this.element.open) this.element.showModal()
    this.element.querySelector("[autofocus], input:not([type=hidden]), textarea")?.focus()
  }

  close() {
    this.element.close()
  }

  backdrop(event) {
    if (event.target === this.element) this.close()
  }

  // A change saved while the dialog stays open: the page reloads once it closes.
  changed() {
    this.stale = true
  }

  closed() {
    if (this.stale) this.reload()
  }

  submitted(event) {
    if (!event.detail.success) return
    this.close()
    event.target.reset?.()
    this.reload()
  }

  reload() {
    this.stale = false
    if (this.reloadValue) Turbo.visit(window.location.href, { action: "replace" })
  }
}
