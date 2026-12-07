import { Controller } from "@hotwired/stimulus"
import { typing } from "controllers/shortcuts_controller"
import { ARTICLES } from "controllers/drop_controller"

// An article list: a keyboard cursor (↑ ↓ Enter), multi-select with
// checkboxes or Shift+arrows and ⌘A, and single-letter actions that run
// on the selection or on the row under the cursor. Rows open their menu
// on right-click and can be dragged onto the sidebar (drop_controller).
export default class extends Controller {
  static targets = ["row", "bulkBar", "bulkAction", "bulkFolder", "bulkName", "bulkNewFolder", "bulkMenu", "count"]

  connect() {
    this.keydown = this.keydown.bind(this)
    document.addEventListener("keydown", this.keydown)
    this.selectionChanged()
  }

  disconnect() {
    document.removeEventListener("keydown", this.keydown)
  }

  rowTargetDisconnected() {
    this.selectionChanged()
  }

  // Keyboard

  keydown(event) {
    if (event.altKey || typing(event)) return
    const meta = event.metaKey || event.ctrlKey

    if (meta && event.key.toLowerCase() === "a") {
      event.preventDefault()
      this.selectAll()
      return
    }
    if (meta) return

    switch (event.key) {
      case "ArrowDown": event.preventDefault(); this.step(1, event.shiftKey); break
      case "ArrowUp": event.preventDefault(); this.step(-1, event.shiftKey); break
      case "j": this.step(1, false); break
      case "k": this.step(-1, false); break
      case "Enter": this.openActive(); break
      case "Escape": this.clearSelection(); this.activate(null); break
      case "x": this.toggleActive(); break
      case "a": case "l": case "m": case "t": case "e": case "d":
        event.preventDefault()
        this.act(event.key)
        break
    }
  }

  step(delta, extend) {
    const rows = this.rowTargets
    if (rows.length === 0) return
    const index = rows.indexOf(this.activeRow)
    const next = index === -1 ? (delta > 0 ? 0 : rows.length - 1) : Math.max(0, Math.min(rows.length - 1, index + delta))
    if (extend) {
      this.checkbox(rows[index === -1 ? next : index]).checked = true
      this.checkbox(rows[next]).checked = true
      this.selectionChanged()
    }
    this.activate(rows[next])
  }

  activate(row) {
    this.rowTargets.forEach((r) => delete r.dataset.active)
    if (row) {
      row.dataset.active = "true"
      row.scrollIntoView({ block: "nearest" })
    }
  }

  get activeRow() {
    return this.rowTargets.find((r) => r.dataset.active === "true")
  }

  openActive() {
    const row = this.activeRow
    if (row) window.Turbo.visit(row.dataset.url)
  }

  toggleActive() {
    const row = this.activeRow
    if (!row) return
    this.checkbox(row).checked = !this.checkbox(row).checked
    this.selectionChanged()
  }

  // A letter runs on the selection if there is one, else on the cursor
  // row by clicking its menu item, so the two paths share one definition.
  act(key) {
    if (this.selected.length > 0) {
      const bulk = { a: "archive", l: "like", d: "delete" }[key]
      if (bulk === "delete" && !confirm("Delete the selected articles?")) return
      if (bulk) return this.submitBulk(bulk)
      if (key === "t") return this.bulkTag()
      if (key === "m") return this.bulkBarTarget.querySelector("[popovertarget]")?.click()
      return
    }
    const row = this.activeRow
    row?.querySelector(`[data-key="${key}"]`)?.click()
  }

  // Selection

  checkbox(row) {
    return row.querySelector("input[type=checkbox]")
  }

  get selected() {
    return this.rowTargets.filter((row) => this.checkbox(row)?.checked)
  }

  selectionChanged() {
    const count = this.selected.length
    if (!this.hasBulkBarTarget) return
    this.bulkBarTarget.classList.toggle("hidden", count === 0)
    this.bulkBarTarget.classList.toggle("flex", count > 0)
    this.element.dataset.selecting = count > 0
    this.countTarget.textContent = `${count} selected`
  }

  selectAll() {
    const all = this.selected.length === this.rowTargets.length
    this.rowTargets.forEach((row) => (this.checkbox(row).checked = !all))
    this.selectionChanged()
  }

  clearSelection() {
    this.rowTargets.forEach((row) => (this.checkbox(row).checked = false))
    this.selectionChanged()
  }

  bulk(event) {
    if (event.params.confirm && !confirm(event.params.confirm)) return
    this.submitBulk(event.params.action, { folder: event.params.folder })
  }

  bulkNewFolder(event) {
    event.preventDefault()
    if (this.bulkNewFolderTarget.value.trim()) this.submitBulk("move", { newFolder: true })
  }

  // From the selection's context menu: the folder menu, where that one was.
  bulkMove() {
    this.openAt(document.getElementById("bulk_move_menu"), ...this.menuPoint)
  }

  // Context menu: a row's own menu, or the selection's when the row is
  // one of several selected.
  contextMenu(event) {
    const row = event.currentTarget
    const several = this.selected.length > 1 && this.selected.includes(row)
    const menu = several ? this.bulkMenuTarget : row.querySelector(":scope > [popover]")
    if (!menu) return
    event.preventDefault()
    if (!several) this.activate(row)
    this.menuPoint = [event.clientX, event.clientY]
    this.afterRelease(event, () => this.openAt(menu, ...this.menuPoint))
  }

  // macOS sends contextmenu on press. A popover opened then is dismissed
  // by the release that follows, which counts as a click outside it, so
  // wait for the button to come up first.
  afterRelease(event, open) {
    if (event.buttons === 0) return open()
    const run = () => {
      clearTimeout(fallback)
      window.removeEventListener("pointerup", run, true)
      setTimeout(open)
    }
    const fallback = setTimeout(run, 600)
    window.addEventListener("pointerup", run, true)
  }

  openAt(menu, x, y) {
    document.querySelectorAll("[popover]:popover-open").forEach((open) => open.hidePopover())
    menu.dataset.popoverPoint = `${x},${y}`
    menu.showPopover()
  }

  // Dragging a selected row takes the whole selection along.
  dragStart(event) {
    const row = event.currentTarget
    const rows = this.selected.includes(row) ? this.selected : [row]
    event.dataTransfer.setData(ARTICLES, JSON.stringify(rows.map((r) => r.dataset.articleId)))
    event.dataTransfer.effectAllowed = "move"

    const ghost = document.createElement("div")
    ghost.className = "drag-ghost"
    ghost.textContent = rows.length === 1 ? row.querySelector(".row-title").textContent : `${rows.length} articles`
    document.body.append(ghost)
    event.dataTransfer.setDragImage(ghost, 12, 12)
    requestAnimationFrame(() => ghost.remove())

    document.documentElement.dataset.dragging = "true"
  }

  dragEnd() {
    delete document.documentElement.dataset.dragging
  }

  bulkTag() {
    const name = prompt("Tag the selected articles with:")
    if (name) this.submitBulk("tag", { name })
  }

  submitBulk(action, { folder = "", name = "", newFolder = false } = {}) {
    this.bulkActionTarget.value = action
    this.bulkFolderTarget.value = folder ?? ""
    this.bulkNameTarget.value = name
    if (!newFolder) this.bulkNewFolderTarget.value = ""
    this.bulkBarTarget.requestSubmit()
  }
}
