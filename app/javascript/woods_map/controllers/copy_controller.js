import { Controller } from "@hotwired/stimulus"

// ⎘ copies its text (a path, a Mermaid source, raw Ruby source, a focus URL)
// to the clipboard and says so for a moment through aria-live. When clipboard
// access is denied, a visible, selectable fallback surfaces the exact intended
// text with honest status and keyboard dismissal. A large Mermaid source is not
// in the page: url names its .mmd route and the text is fetched on copy.
export default class extends Controller {
  static values = { text: String, url: String }

  async copy() {
    // URL and diagram buttons share one fallback for this disclosure.
    const share = this.element.closest("details.share")
    const owner = share || this.element.ownerDocument
    const request = Symbol()
    owner.copyRequest = request
    const current = () => owner.copyRequest === request && this.element.isConnected && (!share || share.open)
    let intended = null
    try {
      if (this.urlValue) {
        const result = await this.copyFromUrl(current)
        if (!current()) return
        intended = result.text
        if (!result.copied) {
          this.showFallback(intended)
          this.announce("Clipboard access was denied. Copy the selected text manually.", false, "Copy manually")
          return
        }
      } else {
        intended = this.textValue || this.element.textContent
        await this.writeText(intended, current)
        if (!current()) return
      }
      this.clearFallback()
      this.announce("Copied", true)
    } catch (_) {
      if (!current()) return
      if (intended != null) {
        this.showFallback(intended)
        this.announce("Clipboard access was denied. Copy the selected text manually.", false, "Copy manually")
      } else {
        this.announce("Copy failed", false, "Copy failed")
      }
    }
  }

  async writeText(value, current) {
    if (navigator.clipboard && navigator.clipboard.writeText) {
      try {
        await navigator.clipboard.writeText(value)
        return
      } catch (_) {
        // Fall through to execCommand fallback (e.g. non-HTTPS Tailscale/LAN origin).
      }
    }
    if (!current()) return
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
  async copyFromUrl(current) {
    let pending = null
    const fetchBody = () => {
      if (!pending) {
        pending = fetch(this.urlValue, { headers: { Accept: "text/plain" }, credentials: "same-origin" })
          .then((response) => {
            if (!response.ok) throw new Error(String(response.status))
            return response.text()
          })
      }
      return pending
    }
    if (window.ClipboardItem && navigator.clipboard && navigator.clipboard.write) {
      try {
        const blob = fetchBody().then((body) => new Blob([body], { type: "text/plain" }))
        await navigator.clipboard.write([new ClipboardItem({ "text/plain": blob })])
        return { copied: true, text: null }
      } catch (_) {
        // Fall back to plain text copy.
      }
    }
    const body = await fetchBody()
    try {
      if (!current()) return
      await this.writeText(body, current)
      return { copied: true, text: body }
    } catch (_) {
      return { copied: false, text: body }
    }
  }

  showFallback(value) {
    const sharePanel = this.element.closest(".share-panel")
    const host = sharePanel || document.querySelector(".wm") || document.body
    this.clearFallback()

    const box = document.createElement("div")
    box.className = sharePanel ? "sh-fallback" : "sh-fallback sh-fallback-floating"
    box.dataset.copyFallback = "true"
    box.setAttribute("role", "region")
    box.setAttribute("aria-label", "Manual copy fallback")

    const head = document.createElement("div")
    head.className = "sh-fallback-head"

    const status = document.createElement("span")
    status.className = "sh-fallback-status"
    status.setAttribute("role", "status")
    status.textContent = "Clipboard access was denied. Copy the selected text manually."

    const actions = document.createElement("div")
    actions.className = "sh-fallback-actions"

    const selectBtn = document.createElement("button")
    selectBtn.type = "button"
    selectBtn.className = "tool"
    selectBtn.dataset.copySelectAll = "true"
    selectBtn.textContent = "Select all"

    const closeBtn = document.createElement("button")
    closeBtn.type = "button"
    closeBtn.className = "tool"
    closeBtn.dataset.copyClose = "true"
    closeBtn.setAttribute("aria-label", "Close manual copy fallback")
    closeBtn.textContent = "Close"

    const field = document.createElement("textarea")
    field.className = "sh-fallback-text"
    field.setAttribute("readonly", "")
    field.setAttribute("aria-label", "Text to copy")
    field.rows = Math.min(6, Math.max(2, value.split("\n").length))
    field.value = value

    const selectText = () => {
      field.focus({ preventScroll: true })
      field.select()
      field.setSelectionRange(0, field.value.length)
      field.scrollIntoView({ block: "nearest", inline: "nearest" })
    }

    const dismiss = () => {
      box.remove()
      if (this.element.isConnected && typeof this.element.focus === "function") {
        this.element.focus({ preventScroll: true })
      }
    }

    selectBtn.addEventListener("click", (event) => {
      event.stopPropagation()
      selectText()
    })
    closeBtn.addEventListener("click", (event) => {
      event.stopPropagation()
      dismiss()
    })
    box.addEventListener("keydown", (event) => {
      if (event.key !== "Escape") return
      event.preventDefault()
      event.stopPropagation()
      dismiss()
    })

    actions.append(selectBtn, closeBtn)
    head.append(status, actions)
    box.append(head, field)
    host.appendChild(box)
    selectText()
  }

  clearFallback() {
    const sharePanel = this.element.closest(".share-panel")
    if (sharePanel) {
      sharePanel.querySelectorAll("[data-copy-fallback]").forEach((node) => node.remove())
    } else {
      document.querySelectorAll(".sh-fallback-floating[data-copy-fallback]").forEach((node) => node.remove())
    }
  }

  announce(message, ok = true, buttonLabel = null) {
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
      if (showText) this.element.textContent = buttonLabel || "Copy failed"
    }
    this.feedbackTimer = setTimeout(() => {
      delete this.element.dataset.copied
      delete this.element.dataset.copyError
      if (showText && this.originalLabel != null) this.element.textContent = this.originalLabel
    }, 1400)
  }
}
