import { Controller } from "@hotwired/stimulus"

// The scroll cliff: `more` on a .hscroll or .tblwrap only while content
// overflows to the right, `more-left` once it has been scrolled. A row of
// links that marks the current page (the page tabs at 390) starts scrolled
// so that link is in view.
export default class extends Controller {
  connect() {
    this.userScrolled = false
    this.update = this.update.bind(this)
    this.onResize = () => {
      if (!this.userScrolled) this.revealCurrent()
      this.update()
    }
    this.markUserScroll = () => { this.userScrolled = true }
    this.observer = new ResizeObserver(this.onResize)
    this.observer.observe(this.element)
    if (this.element.firstElementChild) this.observer.observe(this.element.firstElementChild)
    this.element.addEventListener("scroll", this.update, { passive: true })
    this.element.addEventListener("pointerdown", this.markUserScroll, { passive: true })
    this.element.addEventListener("wheel", this.markUserScroll, { passive: true })
    this.element.addEventListener("touchstart", this.markUserScroll, { passive: true })
    this.revealCurrent()
    this.update()
    if (document.fonts?.ready) {
      document.fonts.ready.then(() => {
        if (!this.element.isConnected || this.userScrolled) return
        this.revealCurrent()
        this.update()
      })
    }
  }

  revealCurrent() {
    const current = this.element.querySelector(':scope > [aria-current="page"], :scope > [aria-selected="true"]')
    if (!current) return
    const box = this.element.getBoundingClientRect()
    const link = current.getBoundingClientRect()
    const style = getComputedStyle(this.element)
    const padLeft = parseFloat(style.paddingLeft) || 0
    const padRight = (parseFloat(style.paddingRight) || 0) + 16
    if (link.right > box.right - padRight) this.element.scrollLeft += Math.ceil(link.right - (box.right - padRight))
    else if (link.left < box.left + padLeft) this.element.scrollLeft -= Math.ceil((box.left + padLeft) - link.left)
  }

  disconnect() {
    this.observer.disconnect()
    this.element.removeEventListener("scroll", this.update)
    this.element.removeEventListener("pointerdown", this.markUserScroll)
    this.element.removeEventListener("wheel", this.markUserScroll)
    this.element.removeEventListener("touchstart", this.markUserScroll)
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
