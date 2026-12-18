import { Controller } from "@hotwired/stimulus"

// The engine's Content-Security-Policy (M8) refuses style attributes, and
// Pele writes its theme variables and geometry into them. Pele hands its SVG
// text to this hook instead of innerHTML: the text is parsed inert with each
// style attribute renamed, so the parser applies none, and each one is then
// set through the CSSOM, which the policy allows. Pele escapes every quote in
// text and attribute values, so ` style="` occurs only as an attribute.
function cssomSvg(svg) {
  const template = document.createElement("template")
  template.innerHTML = svg.replace(/\sstyle="/g, ' data-pele-style="')
  for (const node of template.content.querySelectorAll("[data-pele-style]")) {
    node.style.cssText = node.getAttribute("data-pele-style")
    node.removeAttribute("data-pele-style")
  }
  return template.content
}

// Draws a diagram panel's Mermaid text with Pele (D-21). The text stays in
// the page: without JavaScript, or when Pele refuses the text, the panel
// shows it as it did before; once drawn, "Mermaid text" swaps back to it.
// Pele is loaded on the first panel that needs it, so pages without a
// diagram never fetch it. Colours and fonts come from the --pele-* tokens.
export default class extends Controller {
  static targets = ["source", "canvas", "toggle", "fitGroup", "fitBtn", "fullBtn", "scroller", "message"]
  static values = { label: String, nodeTargetPrefix: String }

  async connect() {
    try {
      const { mount, parse } = await import("pele")
      if (document.fonts) await document.fonts.ready
      if (!this.element.isConnected) return

      // A text Pele refuses (too long, a syntax it does not know) is refused
      // here, before mount: Pele's own error line is styled through an
      // attribute the policy (M8) would refuse and report.
      parse(this.sourceTarget.textContent)

      // Natural width, never wrapped to the panel or scaled down: the body
      // scrolls sideways (C4). The text size is the --dia-fs token.
      const fontSize = parseFloat(getComputedStyle(this.element).getPropertyValue("--dia-fs")) || undefined
      this.mounted = mount(this.canvasTarget, this.sourceTarget.textContent, {
        links: false,
        images: false,
        responsive: false,
        autoDirection: false,
        maxWidth: Infinity,
        fontSize,
        // No zoom controls: they are styled through attributes the policy refuses,
        // and the panel already scrolls sideways at natural width (C4).
        zoom: false,
        sanitize: cssomSvg,
        onError: (error) => this.fail(error)
      })
      if (this.mounted.error) return this.fail(this.mounted.error)

      this.label()
      this.wireNodeTargets()
      this.show(true)
      this.configureFit()
      this.ensureVisibleContent()
    } catch (error) {
      this.fail(error)
    }
  }

  disconnect() {
    this.mounted?.destroy()
    this.mounted = null
  }

  toggle() {
    this.show(this.sourceTarget.hidden === false)
  }

  fitWidth() {
    this.applyFit(true)
  }

  fullSize() {
    this.applyFit(false)
  }

  // Ensure the SVG scales cleanly when fitted, and default to Fit when a
  // diagram overflows moderately (up to 2.4x container width — e.g. Hotspots
  // charts on 390px phones and medium diagrams on desktop) while offering a
  // two-state [Fit width | Full size] segmented toggle on any overflowing diagram.
  configureFit() {
    const svg = this.canvasTarget.querySelector("svg")
    if (!svg) return
    const widthAttr = parseFloat(svg.getAttribute("width")) || svg.getBoundingClientRect().width
    const heightAttr = parseFloat(svg.getAttribute("height")) || svg.getBoundingClientRect().height
    if (!svg.getAttribute("viewBox") && widthAttr > 0 && heightAttr > 0) {
      svg.setAttribute("viewBox", `0 0 ${widthAttr} ${heightAttr}`)
    }
    this.naturalWidth = widthAttr
    const style = getComputedStyle(this.scrollerTarget)
    const padX = (parseFloat(style.paddingLeft) || 0) + (parseFloat(style.paddingRight) || 0)
    const containerWidth = Math.max(160, (this.scrollerTarget.clientWidth || 360) - padX)
    const slightlyWide = widthAttr > containerWidth + 2
    const meaningfulOverflow = widthAttr > containerWidth * 1.12
    if (this.hasFitGroupTarget) this.fitGroupTarget.hidden = !meaningfulOverflow
    if (!slightlyWide) return
    if (!meaningfulOverflow) {
      this.applyFit(true)
      return
    }
    this.applyFit(widthAttr <= containerWidth * 2.4)
  }

  applyFit(fitted) {
    this.element.classList.toggle("is-fit", fitted)
    if (this.hasFitBtnTarget) this.fitBtnTarget.setAttribute("aria-pressed", String(fitted))
    if (this.hasFullBtnTarget) this.fullBtnTarget.setAttribute("aria-pressed", String(!fitted))
    this.scrollerTarget.dispatchEvent(new Event("scroll"))
  }

  // On narrow viewports, wide flowcharts can leave the initial scroll window
  // over empty canvas (or shrink lanes to illegible text); scroll to the
  // leftmost node when full-size and reveal an adjacent lanes table fold on phones.
  ensureVisibleContent() {
    const scroller = this.scrollerTarget
    const svg = this.canvasTarget.querySelector("svg")
    if (!scroller || !svg) return
    const narrow = scroller.clientWidth > 0 && scroller.clientWidth < 500
    if (!narrow) return
    if (!this.element.classList.contains("is-fit") && scroller.scrollWidth > scroller.clientWidth + 4) {
      const scrollerRect = scroller.getBoundingClientRect()
      const items = [...svg.querySelectorAll("g.pele-node, g.pele-cluster")]
      let minLeft = Infinity
      for (const item of items) {
        const rect = item.getBoundingClientRect()
        if (rect.width <= 0 || rect.height <= 0) continue
        const left = rect.left - scrollerRect.left + scroller.scrollLeft
        if (left < minLeft) minLeft = left
      }
      if (Number.isFinite(minLeft) && minLeft > scroller.clientWidth * 0.5) {
        scroller.scrollLeft = Math.max(0, minLeft - 16)
      }
    }
    this.revealLanesTable()
  }

  revealLanesTable() {
    const fold = this.element.parentElement?.querySelector(":scope > details.lanes-table-fold") ||
      this.element.closest(".main")?.querySelector("details.lanes-table-fold")
    if (fold && !fold.open) fold.open = true
  }

  // Name the drawing for assistive technology; the text beside it carries the detail.
  label() {
    const svg = this.canvasTarget.querySelector("svg")
    if (!svg) return
    svg.setAttribute("aria-label", this.labelValue)
  }

  show(drawn) {
    this.canvasTarget.hidden = !drawn
    this.sourceTarget.hidden = drawn
    if (this.hasToggleTarget) {
      this.toggleTarget.hidden = false
      this.toggleTarget.setAttribute("aria-pressed", String(!drawn))
    }
    if (this.hasFitGroupTarget && !drawn) this.fitGroupTarget.hidden = true
    if (this.hasFitGroupTarget && drawn && this.naturalWidth) {
      const style = getComputedStyle(this.scrollerTarget)
      const padX = (parseFloat(style.paddingLeft) || 0) + (parseFloat(style.paddingRight) || 0)
      const containerWidth = Math.max(160, (this.scrollerTarget.clientWidth || 360) - padX)
      this.fitGroupTarget.hidden = !(this.naturalWidth > containerWidth * 1.12)
    }
    // The cliff watches the scroller; the swap changes its width.
    this.scrollerTarget.dispatchEvent(new Event("scroll"))
  }

  // Wire CSP-safe click & keyboard navigation from Pele diagram boxes to their
  // matching detail rows below (e.g. Structure diagram -> #component-<id>).
  wireNodeTargets() {
    if (!this.hasNodeTargetPrefixValue || !this.nodeTargetPrefixValue) return
    const svg = this.canvasTarget.querySelector("svg")
    if (!svg) return
    const prefix = this.nodeTargetPrefixValue
    for (const node of svg.querySelectorAll("g.pele-node[data-id]")) {
      const targetId = `${prefix}${node.dataset.id}`
      if (!document.getElementById(targetId)) continue
      const label = node.textContent.replace(/\s+/g, " ").trim()
      node.classList.add("is-interactive")
      node.setAttribute("role", "button")
      node.setAttribute("tabindex", "0")
      node.setAttribute("aria-label", `Inspect ${label} in table below`)
      const open = (event) => {
        if (event.type === "keydown" && event.key !== "Enter" && event.key !== " ") return
        const row = document.getElementById(targetId)
        if (!row) return
        event.preventDefault()
        const toggle = row.querySelector(".tgl")
        if (toggle && toggle.getAttribute("aria-expanded") !== "true") toggle.click()
        row.scrollIntoView({ behavior: "smooth", block: "center" })
        const focusable = row.querySelector(".struct-group-btn, .tgl, a, button")
        if (focusable) focusable.focus({ preventScroll: true })
      }
      node.addEventListener("click", open)
      node.addEventListener("keydown", open)
    }
  }

  // Pele refused the text (too long, a syntax it does not know) or could
  // not load: say so above the text, as a refusal would. textContent keeps
  // the renderer's message inert.
  fail(error) {
    this.canvasTarget.hidden = true
    this.sourceTarget.hidden = false
    if (this.hasToggleTarget) this.toggleTarget.hidden = true
    this.element.dataset.diagramError = error?.code || "error"
    if (this.hasMessageTarget) {
      const reason = error?.message ? `: ${String(error.message).replace(/\.\s*$/, "")}` : ""
      this.messageTarget.textContent = `The diagram could not be drawn${reason}. The Mermaid text is shown instead.`
      this.messageTarget.hidden = false
    }
    this.revealLanesTable()
    console.warn("woods-map: diagram left as text", error)
  }
}
