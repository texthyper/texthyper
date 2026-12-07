// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"

// The theme lives on <html> for the first paint, but Turbo only swaps
// <body> on a visit, so <body> carries a copy that <html> takes over.
const APPEARANCE_KEYS = ["theme", "autoDark", "condensed", "thumbnails"]
document.addEventListener("turbo:load", () => {
  for (const key of APPEARANCE_KEYS) {
    const value = document.body.dataset[key]
    if (value === undefined) delete document.documentElement.dataset[key]
    else document.documentElement.dataset[key] = value
  }
})
