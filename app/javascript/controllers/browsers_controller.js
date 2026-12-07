import { Controller } from "@hotwired/stimulus"

// The homepage's browser row: the visitor's browser gets the primary install
// button, and the bookmarklet steps back. Brave reports itself as Chrome
// except through navigator.brave; Arc, Vivaldi and Opera install from the
// Chrome Web Store. On iPhone and iPad the Safari extension comes with the
// app. Phones without one, unknown browsers and stores not live yet keep the
// bookmarklet primary.
export default class extends Controller {
  static targets = [ "browser", "desktop", "ios", "install", "bookmarklet" ]

  connect() {
    const { browser, ios } = this.#detect()
    const tile = this.browserTargets.find(tile => tile.dataset.browser === browser)
    if (!tile) return

    tile.dataset.detected = ""
    if (ios) this.#showIosLink(tile)

    const install = this.installTargets.find(link => tile.contains(link) && !link.closest("[hidden]"))
    if (install) {
      install.classList.replace("button-secondary", "button-primary")
      this.bookmarkletTarget.classList.replace("button-primary", "button-secondary")
    }
  }

  #showIosLink(tile) {
    const ios = this.iosTargets.find(element => tile.contains(element))
    const desktop = this.desktopTargets.find(element => tile.contains(element))
    if (!ios) return
    ios.hidden = false
    desktop.hidden = true
  }

  #detect() {
    const ua = navigator.userAgent
    if (/iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1)) return { browser: "safari", ios: true }
    if (/Android|Mobile/.test(ua)) return {}
    if (navigator.brave) return { browser: "brave" }
    if (/Edg\//.test(ua)) return { browser: "edge" }
    if (/Firefox\//.test(ua)) return { browser: "firefox" }
    if (/Chrome\//.test(ua)) return { browser: "chrome" }
    if (/Safari\//.test(ua)) return { browser: "safari" }
    return {}
  }
}
