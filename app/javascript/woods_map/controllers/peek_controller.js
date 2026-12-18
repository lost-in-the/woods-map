import { Controller } from "@hotwired/stimulus"

// The peek drawer (B8-Code): p on a focused reference link, or Alt+click,
// fetches the target's first lines and opens them under the current row;
// ✕ or Escape closes and puts focus back on the reference that opened it.
// A plain click still navigates.
export default class extends Controller {
  connect() {
    this.onKey = (e) => this.key(e)
    this.onClick = (e) => this.click(e)
    this.onCopy = (e) => this.copy(e)
    this.element.addEventListener("keydown", this.onKey)
    this.element.addEventListener("click", this.onClick)
    this.element.addEventListener("copy", this.onCopy)
  }

  disconnect() {
    this.element.removeEventListener("keydown", this.onKey)
    this.element.removeEventListener("click", this.onClick)
    this.element.removeEventListener("copy", this.onCopy)
  }

  key(event) {
    if (event.key === "Escape") { this.close(); return }
    if (event.key !== "p") return
    const link = event.target.closest(".cv .src a[href], .codeview a[data-target][href]")
    if (link) { event.preventDefault(); this.openFor(link) }
  }

  click(event) {
    const ln = event.target.closest(".cv .row[id] > .ln")
    if (ln) {
      const match = /^L(\d+)$/.exec(ln.parentElement?.id || "")
      if (match) {
        const line = Number(match[1])
        window.location.hash = this.constructor.lineHash(line, window.location.hash, event.shiftKey)
      }
      return
    }
    const link = event.target.closest(".cv .src a[href], .codeview a[data-target][href]")
    if (link && event.altKey) { event.preventDefault(); this.openFor(link) }
  }

  copy(event) {
    const selection = window.getSelection()
    if (!selection || selection.isCollapsed || selection.rangeCount === 0) return
    const range = selection.getRangeAt(0)
    const ancestor = range.commonAncestorContainer.nodeType === 1 ? range.commonAncestorContainer : range.commonAncestorContainer.parentElement
    const cv = ancestor?.closest?.(".cv")
    if (!cv || !this.element.contains(cv) || ancestor.closest(".peek")) return
    const text = this.constructor.extractSelectedSource(cv, range)
    if (text === null || !event.clipboardData) return
    event.clipboardData.setData("text/plain", text)
    event.preventDefault()
  }

  async openFor(link) {
    this.remove()
    this.opener = link
    const anchor = link.closest(".row, .dl, pre.codeview")
    if (!anchor) return
    try {
      const response = await fetch(this.constructor.peekUrl(link.getAttribute("href")), { headers: { Accept: "text/html" } })
      if (!response.ok) return
      const html = await response.text()
      const holder = document.createElement("div")
      holder.innerHTML = html
      this.peek = holder.firstElementChild
      anchor.insertAdjacentElement("afterend", this.peek)
      this.peek.querySelector("a, button")?.focus()
    } catch (_) {
      this.peek = null
    }
  }

  // Plain click sets a single source anchor (#L14); Shift+click extends an
  // existing anchor into an explicit inclusive range (#L3-L8), keeping a
  // single-line click distinct from a range.
  static lineHash(line, currentHash, shiftKey) {
    if (shiftKey) {
      const anchor = /^#L(\d+)(?:-L(\d+))?$/.exec(currentHash || "")
      if (anchor) {
        const from = Number(anchor[1])
        const start = Math.min(from, line)
        const end = Math.max(from, line)
        return start === end ? `L${start}` : `L${start}-L${end}`
      }
    }
    return `L${line}`
  }

  // Extract only raw source lines (.row > .src) intersected by a DOM Range,
  // excluding line numbers, heat strips, marginalia notes, and fold chrome.
  static extractSelectedSource(cv, range) {
    const cells = [...cv.querySelectorAll(".row > .src")].filter((el) => el.closest(".cv") === cv && !el.closest(".peek"))
    const lines = []
    for (const cell of cells) {
      const sub = document.createRange()
      sub.selectNodeContents(cell)
      if (range.compareBoundaryPoints(Range.START_TO_END, sub) <= 0) continue
      if (range.compareBoundaryPoints(Range.END_TO_START, sub) >= 0) continue
      if (range.compareBoundaryPoints(Range.START_TO_START, sub) > 0) sub.setStart(range.startContainer, range.startOffset)
      if (range.compareBoundaryPoints(Range.END_TO_END, sub) < 0) sub.setEnd(range.endContainer, range.endOffset)
      lines.push(sub.toString())
    }
    return lines.length > 0 ? lines.join("\n") : null
  }

  // The unit's peek route: a reference link may carry a line (#L48, a method
  // link), which the peek opens at, or a query (?since=), which it drops.
  static peekUrl(href) {
    const url = new URL(href, window.location.href)
    const line = /^#L(\d+)$/.exec(url.hash)
    // A trailing slash belongs to the identifier (GET /); the route keeps it.
    return `${url.pathname}/peek${line ? `?line=${line[1]}` : ""}`
  }

  close() {
    if (!this.peek) return
    this.remove()
    if (this.opener?.isConnected) this.opener.focus()
  }

  remove() {
    if (this.peek) { this.peek.remove(); this.peek = null }
  }
}
