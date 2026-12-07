import { Controller } from "@hotwired/stimulus"

// The Notes page: opens the share dialog for a highlight card.
export default class extends Controller {
  share(event) {
    window.dispatchEvent(new CustomEvent("card:open", { detail: { id: event.params.id, note: event.params.note === true || event.params.note === "true" } }))
  }
}
