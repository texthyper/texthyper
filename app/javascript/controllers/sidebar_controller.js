import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["panel"]

  toggle() {
    if (!this.hasPanelTarget) return
    const panel = this.panelTarget
    const open = panel.classList.toggle("hidden")
    panel.classList.toggle("fixed", !open)
    panel.classList.toggle("inset-y-0", !open)
    panel.classList.toggle("left-0", !open)
    panel.classList.toggle("z-40", !open)
    panel.classList.toggle("flex", !open)
  }
}
