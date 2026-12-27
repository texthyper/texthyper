import { Controller } from "@hotwired/stimulus"

// Split-looking login code UI backed by one real <input>.
//
// Why one input (not six): Safari's one-time-code autofill, iOS Mail code
// suggestions, paste, and screen readers all target a single field. The six
// boxes are a visual mirror; the transparent input on top owns focus, value,
// and submission. Typing, paste, and autofill all land on that field and fire
// the same input event we already auto-submit on.
export default class extends Controller {
  static targets = ["input", "slot"]
  static values = { length: { type: Number, default: 6 } }

  connect() {
    // Progressive enhancement: the markup renders a visible text input, so a
    // JS failure degrades to a plain field instead of invisible typing. Only
    // once this controller is live (and the slots will mirror the value) does
    // the real input turn into a transparent overlay.
    this.inputTarget.classList.remove("text-ink")
    this.inputTarget.classList.add("text-transparent", "caret-transparent", "selection:bg-transparent")
    this.updateSlots()
  }

  update() {
    const input = this.inputTarget
    const digits = this.digitsOf(input.value).slice(0, this.lengthValue)

    if (input.value !== digits) {
      // Count digits before the caret first: assigning value moves the caret
      // to the end, which would yank a mid-code edit to position 6.
      const caretEnd = input.selectionStart ?? input.value.length
      const caret = Math.min(this.digitsOf(input.value.slice(0, caretEnd)).length, digits.length)
      input.value = digits
      input.setSelectionRange(caret, caret)
    }

    // Editing after a failed submit re-arms auto-submit for the corrected code.
    if (digits.length < this.lengthValue) this.submitted = false

    this.updateSlots()

    if (digits.length === this.lengthValue && !this.submitted) {
      this.submitted = true
      this.element.requestSubmit()
    }
  }

  // The form posts without Turbo, which would disable the button itself; a
  // click during the auto-submit would post the code twice.
  submitting() {
    this.element.querySelector("[type=submit]").disabled = true
  }

  // Clicks land on the overlay input; keep the active slot in sync when the
  // caret moves via arrows or tap-to-position.
  syncCaret() {
    this.updateSlots()
  }

  // NFKC folds full-width digits (１２２９２６ from CJK IME keyboards) into
  // ASCII before non-digits are stripped, instead of losing them entirely.
  digitsOf(value) {
    return value.normalize("NFKC").replace(/\D/g, "")
  }

  updateSlots() {
    if (!this.hasSlotTarget) return

    const input = this.inputTarget
    const digits = input.value
    const focused = document.activeElement === input
    // Prefer the caret; when focused at the end of a partial code, highlight
    // the next empty slot (Slack-style "where the next digit goes").
    let activeIndex = 0
    if (focused) {
      const caret = input.selectionStart ?? digits.length
      activeIndex = Math.min(caret, Math.max(digits.length, 0), this.lengthValue - 1)
      if (caret >= digits.length && digits.length < this.lengthValue) {
        activeIndex = digits.length
      }
    }

    this.slotTargets.forEach((slot, index) => {
      slot.textContent = digits[index] || ""
      if (focused && index === activeIndex) {
        slot.setAttribute("data-active", "")
      } else {
        slot.removeAttribute("data-active")
      }
    })
  }
}
