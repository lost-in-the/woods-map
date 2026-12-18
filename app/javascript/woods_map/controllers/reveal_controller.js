import { Controller } from "@hotwired/stimulus"

// Brings the source line a #L<n> fragment names into view. The code view's rows
// are display:contents wrappers (they own no box), so the browser's own fragment
// scroll finds nothing to move to; the line's visible cell is scrolled instead.
// Any other fragment whose target sits inside a closed disclosure (the facts
// line's link to Details, #relations) opens that disclosure first, on load,
// on hashchange and on the click that names the same fragment again.
export default class extends Controller {
  connect() {
    this.onHash = () => this.reveal()
    this.onClick = (event) => {
      const link = event.target.closest && event.target.closest('a[href^="#"]')
      if (link) this.open(link.getAttribute("href").slice(1))
    }
    window.addEventListener("hashchange", this.onHash)
    document.addEventListener("click", this.onClick)
    requestAnimationFrame(this.onHash)
  }

  disconnect() {
    window.removeEventListener("hashchange", this.onHash)
    document.removeEventListener("click", this.onClick)
  }

  reveal() {
    const hash = window.location.hash
    this.clearRangeHighlight()
    const parsed = this.constructor.parseLineHash(hash)
    if (!parsed) { this.open(hash.slice(1)); return }
    if (parsed.end !== null) {
      for (const row of document.querySelectorAll(".cv .row[id]")) {
        const match = /^L(\d+)$/.exec(row.id)
        if (!match) continue
        const line = Number(match[1])
        if (Number.isSafeInteger(line) && line >= parsed.start && line <= parsed.end) {
          row.classList.add("row-hl")
        }
      }
    }
    const source = document.querySelector(`.cv [id="L${parsed.start}"] .src`)
    if (source) source.scrollIntoView({ block: "center", inline: "nearest" })
  }

  clearRangeHighlight() {
    document.querySelectorAll(".cv .row.row-hl").forEach((row) => row.classList.remove("row-hl"))
  }

  // #L14 is a single source anchor (end: null); #L3-L8 is an explicit inclusive range.
  static parseLineHash(hash) {
    const match = /^#L(\d+)(?:-L(\d+))?$/.exec(hash || "")
    if (!match) return null
    const first = Number(match[1])
    if (!Number.isSafeInteger(first) || first <= 0) return null
    if (!match[2]) return { start: first, end: null }
    const second = Number(match[2])
    if (!Number.isSafeInteger(second) || second <= 0) return null
    const start = Math.min(first, second)
    const end = Math.max(first, second)
    return start === end ? { start, end: null } : { start, end }
  }

  // @param id [String] a fragment, without the #
  open(id) {
    if (!id) return
    let target = null
    try { target = document.getElementById(decodeURIComponent(id)) } catch (_error) { return }
    for (let node = target && target.parentElement; node; node = node.parentElement) {
      if (node.tagName === "DETAILS" && !node.open) node.open = true
    }
  }
}
