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
    const match = /^#L(\d+)$/.exec(hash)
    if (!match) { this.open(hash.slice(1)); return }
    const source = document.querySelector(`.cv [id="L${match[1]}"] .src`)
    if (source) source.scrollIntoView({ block: "center", inline: "nearest" })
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
