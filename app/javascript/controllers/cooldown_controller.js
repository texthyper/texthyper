import { Controller } from "@hotwired/stimulus"

// A button that only becomes available after a wait, counting down in its
// label ("Send a new code in 30s"), e.g. so a resend doesn't go out while
// the first email is still on its way.
export default class extends Controller {
  static targets = ["button", "label"]
  static values = { seconds: Number, text: String }

  connect() {
    this.remaining = this.secondsValue
    this.tick()
    this.timer = setInterval(() => this.tick(), 1000)
  }

  disconnect() {
    clearInterval(this.timer)
  }

  tick() {
    if (this.remaining > 0) {
      this.buttonTarget.disabled = true
      this.labelTarget.textContent = `${this.textValue} in ${this.remaining}s`
      this.remaining--
    } else {
      clearInterval(this.timer)
      this.buttonTarget.disabled = false
      this.labelTarget.textContent = this.textValue
    }
  }
}
