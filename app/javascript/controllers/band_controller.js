import { Controller } from "@hotwired/stimulus"

// The header on a page that opens on a yellow band: yellow while it is over
// the band, the usual canvas once the band has scrolled past it.
export default class extends Controller {
  static values = { selector: String }

  connect() {
    this.observer = new IntersectionObserver(([ entry ]) => {
      this.element.classList.toggle("band", entry.isIntersecting)
    }, { rootMargin: `-${this.element.offsetHeight}px 0px 0px 0px` })
    this.observer.observe(document.querySelector(this.selectorValue))
  }

  disconnect() {
    this.observer.disconnect()
  }
}
