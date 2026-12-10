import { Controller } from "@hotwired/stimulus"

// The scroll cliff: `more` on a .hscroll or .tblwrap only while content
// overflows to the right, `more-left` once it has been scrolled. A row of
// links that marks the current page (the page tabs at 390) starts scrolled
// so that link is in view.
export default class extends Controller {
  connect() {
    this.update = this.update.bind(this)
    this.observer = new ResizeObserver(this.update)
    this.observer.observe(this.element)
    if (this.element.firstElementChild) this.observer.observe(this.element.firstElementChild)
    this.element.addEventListener("scroll", this.update, { passive: true })
    this.revealCurrent()
    this.update()
  }

  revealCurrent() {
    const current = this.element.querySelector(':scope > [aria-current="page"], :scope > [aria-current="true"], :scope > [aria-selected="true"]')
    if (!current) return
    const box = this.element.getBoundingClientRect()
    const link = current.getBoundingClientRect()
    if (link.right > box.right) this.element.scrollLeft += link.right - box.right + 16
    else if (link.left < box.left) this.element.scrollLeft -= box.left - link.left + 16
  }

  disconnect() {
    this.observer.disconnect()
    this.element.removeEventListener("scroll", this.update)
  }

  update() {
    const el = this.element
    const overflow = el.scrollWidth - el.clientWidth
    el.classList.toggle("more", overflow > 1 && el.scrollLeft < overflow - 1)
    el.classList.toggle("more-left", el.scrollLeft > 1)
    // Keep optional value guidance truthful as content and its container resize.
    const label = el.dataset.cliffScrollLabel
    if (label) {
      el.setAttribute("aria-label", label + (overflow > 1 ? "; scroll horizontally within this value" : ""))
      el.classList.add("cliff-ready")
    }
    // A region that scrolls must be reachable with the keyboard.
    if (overflow > 1 || el.scrollHeight - el.clientHeight > 1) el.setAttribute("tabindex", "0")
    else el.removeAttribute("tabindex")
  }
}
