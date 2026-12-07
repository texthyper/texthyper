import { Controller } from "@hotwired/stimulus"

// A form that submits itself as soon as it appears: the emailed-link
// confirmation pages, where the GET only renders and the PATCH does the
// work, so that a link scanner's prefetch signs nobody in. When Turnstile is
// configured its widget submits the form once it has a token instead; this
// is for when it isn't (development, or Turnstile switched off).
export default class extends Controller {
  connect() {
    this.element.requestSubmit()
  }
}
