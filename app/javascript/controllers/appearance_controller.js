import { Controller } from "@hotwired/stimulus"
import { request } from "request"

// Theme, auto dark, list density and thumbnails: applied to <html> at once
// and saved to the account.
export default class extends Controller {
  static targets = ["theme"]
  static values = { url: String }

  setTheme(event) {
    const theme = event.params.theme
    this.apply("theme", theme)
    this.themeTargets.forEach((button) => {
      const current = button.dataset.appearanceThemeParam === theme
      if (button.classList.contains("rounded-full")) {
        button.classList.toggle("ring-2", current)
        button.classList.toggle("ring-ink", current)
      } else {
        button.classList.toggle("border-accent", current)
        button.classList.toggle("border-line", !current)
      }
    })
    this.save({ theme })
  }

  toggle(event) {
    const key = event.params.key
    const value = event.target.checked
    this.apply(camelize(key), value)
    this.save({ [key]: value })
  }

  apply(key, value) {
    document.documentElement.dataset[key] = value
    document.body.dataset[key] = value
  }

  // Reader text settings share the same endpoint.
  set(changes) {
    return this.save(changes)
  }

  save(changes) {
    return request(this.urlValue, { method: "PATCH", body: { appearance: changes } })
  }
}

function camelize(key) {
  return key.replace(/_(\w)/g, (_, c) => c.toUpperCase())
}
