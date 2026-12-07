import { Controller } from "@hotwired/stimulus"

// Positions a native [popover] next to the button that opened it
// ([popovertarget]), since anchor positioning is not everywhere yet, or at
// the point left in data-popover-point by whoever opened it.
export default class extends Controller {
  static values = { placement: { type: String, default: "bottom-end" } }

  connect() {
    this.element.addEventListener("toggle", this.toggled)
  }

  disconnect() {
    this.element.removeEventListener("toggle", this.toggled)
  }

  toggled = (event) => {
    if (event.newState !== "open") return
    const point = this.element.dataset.popoverPoint
    delete this.element.dataset.popoverPoint
    const anchor = document.querySelector(`[popovertarget="${this.element.id}"]`)
    if (point) this.positionAt(...point.split(",").map(Number))
    else if (anchor) this.position(anchor)
    this.element.querySelector("button, a, input")?.focus()
  }

  // For a context menu: at the pointer, flipped up when it would run off the bottom.
  positionAt(x, y) {
    const p = this.element.getBoundingClientRect()
    const top = y + p.height > window.innerHeight - 8 ? y - p.height : y
    this.element.style.top = `${Math.max(8, top)}px`
    this.element.style.left = `${Math.max(8, Math.min(x, window.innerWidth - p.width - 8))}px`
  }

  position(anchor) {
    const a = anchor.getBoundingClientRect()
    const p = this.element.getBoundingClientRect()
    const gap = 4
    const [side, align] = this.placementValue.split("-")

    let top = side === "top" ? a.top - p.height - gap : a.bottom + gap
    let left = align === "end" ? a.right - p.width : a.left

    if (top + p.height > window.innerHeight - 8) top = a.top - p.height - gap
    if (top < 8) top = 8
    left = Math.max(8, Math.min(left, window.innerWidth - p.width - 8))

    this.element.style.top = `${top}px`
    this.element.style.left = `${left}px`
  }
}
