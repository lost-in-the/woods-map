import { Controller } from "@hotwired/stimulus"

// ⎘ copies its text (a path, a Mermaid source, a focus URL) to the clipboard
// and says so for a moment through aria-live. A large Mermaid source is not
// in the page: url names its .mmd route and the text is fetched on copy.
export default class extends Controller {
  static values = { text: String, url: String }

  async copy() {
    try {
      if (this.urlValue) await this.copyFromUrl()
      else await this.writeText(this.textValue || this.element.textContent)
      this.announce("Copied", true)
    } catch (_) {
      this.announce("Copy failed", false)
    }
  }

  async writeText(value) {
    if (navigator.clipboard && navigator.clipboard.writeText) {
      try {
        await navigator.clipboard.writeText(value)
        return
      } catch (_) {
        // Fall through to execCommand fallback (e.g. non-HTTPS Tailscale/LAN origin).
      }
    }
    const prior = document.activeElement
    const area = document.createElement("textarea")
    area.value = value
    area.setAttribute("readonly", "")
    area.setAttribute("aria-hidden", "true")
    area.className = "copy-staging"
    document.body.appendChild(area)
    area.focus({ preventScroll: true })
    area.select()
    area.setSelectionRange(0, value.length)
    let copied = false
    try {
      copied = document.execCommand("copy")
    } finally {
      const hadFocus = document.activeElement === area
      area.remove()
      if (hadFocus && prior && prior.isConnected && typeof prior.focus === "function") {
        prior.focus({ preventScroll: true })
      }
    }
    if (!copied) throw new Error("execCommand copy failed")
  }

  // A ClipboardItem keeps the click's activation while the text arrives.
  async copyFromUrl() {
    const text = () => fetch(this.urlValue, { headers: { Accept: "text/plain" }, credentials: "same-origin" })
      .then((response) => { if (!response.ok) throw new Error(String(response.status)); return response.text() })
    if (window.ClipboardItem && navigator.clipboard && navigator.clipboard.write) {
      try {
        const blob = text().then((body) => new Blob([body], { type: "text/plain" }))
        await navigator.clipboard.write([new ClipboardItem({ "text/plain": blob })])
        return
      } catch (_) {
        // Fall back to plain text copy.
      }
    }
    await this.writeText(await text())
  }

  announce(message, ok = true) {
    let live = document.getElementById("wm-live")
    if (!live) {
      live = document.createElement("div")
      live.id = "wm-live"
      live.className = "sr-only"
      live.setAttribute("aria-live", "polite")
      document.body.appendChild(live)
    }
    live.textContent = ""
    setTimeout(() => { live.textContent = message }, 50)
    clearTimeout(this.feedbackTimer)
    if (this.originalLabel == null) this.originalLabel = this.element.textContent
    const showText = this.originalLabel.trim().length > 2
    if (ok) {
      delete this.element.dataset.copyError
      this.element.dataset.copied = "true"
      if (showText) this.element.textContent = "✓ Copied"
    } else {
      delete this.element.dataset.copied
      this.element.dataset.copyError = "true"
      if (showText) this.element.textContent = "Copy failed"
    }
    this.feedbackTimer = setTimeout(() => {
      delete this.element.dataset.copied
      delete this.element.dataset.copyError
      if (showText && this.originalLabel != null) this.element.textContent = this.originalLabel
    }, 1400)
  }
}
