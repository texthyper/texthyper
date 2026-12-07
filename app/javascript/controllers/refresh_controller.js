import { Controller } from "@hotwired/stimulus"

// Reloads the enclosing <turbo-frame> from the current page on an
// interval, for status that changes in the background (exports, imports).
// Rendered inside the frame only while something is running, so the
// refreshing stops once the frame re-renders without it.
export default class extends Controller {
  static values = { interval: { type: Number, default: 3000 } }

  connect() {
    this.timer = setInterval(() => this.reload(), this.intervalValue)
  }

  disconnect() {
    clearInterval(this.timer)
  }

  reload() {
    if (document.hidden) return
    const frame = this.element.closest("turbo-frame")
    if (!frame) return
    if (frame.src) {
      frame.reload()
    } else {
      frame.src = window.location.href
    }
  }
}
