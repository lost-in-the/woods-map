import { Controller } from "@hotwired/stimulus"

// The Share menu (E-6, E-7) is a native <details> disclosure: Enter or Space
// on the summary opens it, Escape or a click outside closes it and focus
// returns to the summary. On opening, the focus URL gains the established line
// anchor (#L14) or explicit inclusive range (#L3-L8) without inferring a range
// from a single anchor, updates the anchor preview, and lists each diagram
// export on the page (D-25, #76).
export default class extends Controller {
  static targets = ["url", "copyUrl", "diagrams", "anchor"]

  connect() {
    this.base = this.urlTarget.textContent.trim()
    this.onOutside = (event) => {
      if (!this.element.open || this.element.contains(event.target)) return
      this.clearFallbacks()
      this.element.open = false
    }
    document.addEventListener("click", this.onOutside)
  }

  disconnect() {
    document.removeEventListener("click", this.onOutside)
  }

  toggle() {
    this.clearFallbacks()
    if (!this.element.open) return
    const { hash, label } = this.parseLineHash(window.location.hash)
    const url = this.base.split("#")[0] + hash
    this.urlTarget.textContent = url
    this.copyUrlTarget.dataset.copyTextValue = url
    if (this.hasAnchorTarget) {
      this.anchorTarget.textContent = label
      this.anchorTarget.hidden = label === ""
    }
    this.fillDiagrams()
  }

  parseLineHash(rawHash) {
    const single = rawHash.match(/^#L([1-9]\d*)$/)
    if (single) {
      const line = this.parsePositiveLine(single[1])
      if (!line) return { hash: "", label: "" }
      return { hash: `#L${line}`, label: `Line anchor #L${line} (single line)` }
    }
    const range = rawHash.match(/^#L([1-9]\d*)-L([1-9]\d*)$/)
    if (range) {
      const a = this.parsePositiveLine(range[1])
      const b = this.parsePositiveLine(range[2])
      if (!a || !b) return { hash: "", label: "" }
      const start = Math.min(a, b)
      const end = Math.max(a, b)
      if (start === end) return { hash: `#L${start}`, label: `Line anchor #L${start} (single line)` }
      return { hash: `#L${start}-L${end}`, label: `Line selection #L${start}-L${end} (inclusive range)` }
    }
    return { hash: "", label: "" }
  }

  parsePositiveLine(raw) {
    if (!/^[1-9]\d*$/.test(raw)) return null
    const value = Number(raw)
    return Number.isSafeInteger(value) && value >= 1 ? value : null
  }

  clearFallbacks() {
    delete this.element.copyRequest
    this.element.querySelectorAll(".sh-fallback").forEach((node) => node.remove())
  }

  close(event) {
    if (event) {
      event.preventDefault()
      event.stopPropagation()
    }
    this.clearFallbacks()
    this.element.open = false
    this.element.querySelector("summary")?.focus()
  }

  key(event) {
    if (event.key !== "Escape" || !this.element.open) return
    this.close(event)
  }

  // One row per diagram export on the page (components/mermaid_tools): copy
  // its Mermaid text, link its stable .mmd URL when the page has one, and copy
  // it for a pull-request comment, or say why a comment cannot hold it.
  fillDiagrams() {
    const list = this.diagramsTarget
    list.querySelectorAll("button, a, .lyr").forEach((node) => node.remove())
    const key = (tool) => `${tool.dataset.mermaidName}\u0000${tool.dataset.mermaidHref || ""}`
    const outside = (tool) => !this.element.contains(tool)
    const comments = new Map()
    for (const tool of document.querySelectorAll("[data-pr-comment], [data-pr-comment-refusal]")) {
      if (outside(tool) && !comments.has(key(tool))) comments.set(key(tool), tool)
    }
    // One row per distinct text: the Graph tab's canvas and its flowchart fallback export the same diagram.
    const seen = new Set()
    // A text over the inline budget is not in the page: its tool copies from its .mmd route.
    const tools = [...document.querySelectorAll("[data-mermaid-name][data-copy-text-value]:not([data-pr-comment]), [data-mermaid-name][data-copy-url-value]")].filter((tool) => {
      const text = `${tool.dataset.copyTextValue || tool.dataset.copyUrlValue}\u0000${tool.dataset.mermaidHref || ""}`
      if (!outside(tool) || seen.has(text)) return false
      seen.add(text)
      return true
    })
    for (const tool of tools) {
      const title = tool.dataset.mermaidName
      list.appendChild(this.copyButton(`⎘ ${title}`, `Copy the Mermaid text of ${title}`, tool.dataset.copyTextValue, tool.dataset.copyUrlValue))
      if (tool.dataset.mermaidHref) {
        const link = document.createElement("a")
        link.className = "tool"
        link.href = tool.dataset.mermaidHref
        link.type = "text/plain"
        link.textContent = "⤓ .mmd"
        link.setAttribute("aria-label", `${title} as Mermaid text, ${tool.dataset.mermaidHref}`)
        list.appendChild(link)
      }
      const comment = comments.get(key(tool))
      if (comment?.dataset.prComment !== undefined) {
        list.appendChild(this.copyButton("⎘ for PR comment", `for PR comment: copy ${title} as a GitHub pull-request comment`, comment.dataset.copyTextValue))
      } else if (comment) {
        const note = document.createElement("span")
        note.className = "lyr"
        note.textContent = `${title}: ${comment.dataset.prCommentRefusal}`
        list.appendChild(note)
      }
    }
    list.hidden = tools.length === 0
  }

  copyButton(text, label, value, url) {
    const button = document.createElement("button")
    button.type = "button"
    button.className = "tool"
    button.textContent = text
    button.setAttribute("aria-label", label)
    button.dataset.controller = "copy"
    if (url) button.dataset.copyUrlValue = url
    else button.dataset.copyTextValue = value
    button.dataset.action = "copy#copy"
    return button
  }
}
