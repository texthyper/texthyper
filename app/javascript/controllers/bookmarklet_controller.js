import { Controller } from "@hotwired/stimulus"

// Clicking the bookmarklet on the settings or help page would save that
// page; it is meant to be dragged to the bookmarks bar.
export default class extends Controller {
  explain(event) {
    event.preventDefault()
    alert("Drag this button to your bookmarks bar, then click it on any page you want to save.")
  }
}
