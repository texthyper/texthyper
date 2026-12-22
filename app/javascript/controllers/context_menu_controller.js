import { Controller } from "@hotwired/stimulus"

// Opens the [popover] inside the element on right-click, at the pointer.
export default class extends Controller {
  static targets = ["menu"]

  open(event) {
    if (this.menuTarget.contains(event.target)) return
    event.preventDefault()
    const { clientX, clientY } = event
    afterRelease(event, () => openAt(this.menuTarget, clientX, clientY))
  }
}

// macOS sends contextmenu on press. A popover opened then is dismissed
// by the release that follows, which counts as a click outside it, so
// wait for the button to come up first.
export function afterRelease(event, open) {
  if (event.buttons === 0) return open()
  const run = () => {
    clearTimeout(fallback)
    window.removeEventListener("pointerup", run, true)
    setTimeout(open)
  }
  const fallback = setTimeout(run, 600)
  window.addEventListener("pointerup", run, true)
}

export function openAt(menu, x, y) {
  document.querySelectorAll("[popover]:popover-open").forEach((open) => open.hidePopover())
  menu.dataset.popoverPoint = `${x},${y}`
  menu.showPopover()
}
