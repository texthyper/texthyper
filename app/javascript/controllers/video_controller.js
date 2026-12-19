import { Controller } from "@hotwired/stimulus"

// A video's thumbnail until it's played: the YouTube player loads only on
// a click, then plays in its place. The thumbnail comes back before Turbo
// caches the page, so going back to it doesn't start the video again.
export default class extends Controller {
  static values = { embedUrl: String, title: String }

  connect() {
    this.thumbnail = this.element.firstElementChild
    this.restore = () => this.element.replaceChildren(this.thumbnail)
    document.addEventListener("turbo:before-cache", this.restore)
  }

  disconnect() {
    document.removeEventListener("turbo:before-cache", this.restore)
  }

  play() {
    const frame = document.createElement("iframe")
    frame.src = `${this.embedUrlValue}?autoplay=1&rel=0`
    frame.title = this.titleValue
    frame.allow = "autoplay; encrypted-media; picture-in-picture; fullscreen"
    frame.allowFullscreen = true
    frame.referrerPolicy = "strict-origin-when-cross-origin"
    frame.className = "size-full"
    this.element.replaceChildren(frame)
  }
}
