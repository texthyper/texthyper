import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["source"]

  select(event) {
    event.target.select()
  }

  async copy(event) {
    const text = this.hasSourceTarget ? this.sourceTarget.value : event.params.text
    await navigator.clipboard.writeText(text)
    this.flash(event.currentTarget)
  }

  // Copies the text a URL serves (an article's highlights as Markdown).
  async copyFrom(event) {
    const button = event.currentTarget
    const response = await fetch(event.params.url, { headers: { Accept: "text/markdown, text/plain" } })
    if (!response.ok) return this.flash(button, "Could not copy")
    await navigator.clipboard.writeText(await response.text())
    this.flash(button)
  }

  flash(button, label = "Copied") {
    const original = button.innerHTML
    button.textContent = label
    setTimeout(() => (button.innerHTML = original), 1500)
  }
}
