import { Controller } from "@hotwired/stimulus"

// Clicks the "Load more" link when it scrolls into view.
export default class extends Controller {
  connect() {
    this.observer = new IntersectionObserver((entries) => {
      if (entries.some((entry) => entry.isIntersecting)) this.load()
    }, { rootMargin: "400px" })
    this.observer.observe(this.element)
  }

  disconnect() {
    this.observer?.disconnect()
  }

  load() {
    if (this.loading) return
    this.loading = true
    this.element.textContent = "Loading…"
    this.element.click()
  }
}
