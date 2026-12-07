import { Controller } from "@hotwired/stimulus"

// Toggles its content targets after a while: a fallback revealed when
// something stalls, or a note that a wait has grown long. With `since` (a
// timestamp) the clock started then, not when the element connected, so a
// page opened or re-rendered mid-wait shows the toggled state at the right
// moment, or at once if it has already passed.
//
// Connects to data-controller="timed-toggle"
export default class extends Controller {
  static values = { timeInSeconds: Number, since: String }
  static targets = ["content"]

  connect() {
    this.timeout = setTimeout(() => this.toggle(), this.delay);
  }

  disconnect() {
    clearTimeout(this.timeout);
  }

  toggle() {
    this.contentTargets.forEach((target) => target.classList.toggle("hidden"));
  }

  get delay() {
    const elapsed = this.hasSinceValue ? Date.now() - Date.parse(this.sinceValue) : 0
    return Math.max(this.timeInSecondsValue * 1000 - elapsed, 0)
  }
}
