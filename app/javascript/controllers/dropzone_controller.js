import { Controller } from "@hotwired/stimulus"

// A file field drawn as a drop area: the transparent input covers it, so a
// file dropped anywhere on it lands in the input, and choosing or dropping
// one sends the form.
export default class extends Controller {
  over() {
    this.element.dataset.over = ""
  }

  leave() {
    delete this.element.dataset.over
  }

  submit() {
    this.leave()
    this.element.closest("form").requestSubmit()
  }
}
