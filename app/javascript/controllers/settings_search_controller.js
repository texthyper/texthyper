import { Controller } from "@hotwired/stimulus"

// The settings sidebar's search (settings/_nav). Every page and everything
// on it is already rendered as a hidden result; typing shows the ones whose
// words match and swaps them in for the page list.
export default class extends Controller {
  static targets = ["input", "pages", "results", "result", "empty"]

  filter() {
    const words = this.inputTarget.value.trim().toLowerCase().split(/\s+/).filter(Boolean)
    const searching = words.length > 0

    this.pagesTarget.hidden = searching
    this.resultsTarget.hidden = !searching

    let matches = 0
    this.resultTargets.forEach((result) => {
      const match = searching && words.every((word) => result.dataset.terms.includes(word))
      result.hidden = !match
      if (match) matches++
    })
    this.emptyTarget.hidden = !searching || matches > 0
  }

  clear() {
    this.inputTarget.value = ""
    this.filter()
  }
}
