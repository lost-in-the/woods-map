import { Controller } from "@hotwired/stimulus"

// Global Display & Accessibility preferences, persisted per browser under a
// separate key from Code-tab reading settings so saving one never wipes the
// other. Pre-paint script in the layout applies the same attributes before
// first render to prevent any theme flash.
const KEY = "woods_map.display"
const THEMES = ["dark", "violet", "hc", "light", "system"]
const THEME_NAMES = {
  dark: "Coop at Night",
  violet: "Night Violet",
  hc: "High contrast",
  light: "Daylight",
  system: "Match system"
}
const TEXTS = ["md", "lg", "xl"]
const MOTIONS = ["system", "reduce", "full"]

function normalizeTheme(choice) {
  if (choice === "coop") return "dark"
  return THEMES.includes(choice) ? choice : "dark"
}

function readPrefs(storage) {
  try {
    const raw = JSON.parse(storage.getItem(KEY) || "{}")
    return raw && typeof raw === "object" ? raw : {}
  } catch (_) { return {} }
}

export default class extends Controller {
  static targets = ["dialog", "form", "status"]

  connect() {
    this.prefs = readPrefs(this.storage())
    this.media = window.matchMedia?.("(prefers-color-scheme: light)") || null
    this.onMedia = () => { if (this.prefs.theme === "system") this.apply() }
    this.media?.addEventListener?.("change", this.onMedia)
    this.onKey = (event) => this.key(event)
    document.addEventListener("keydown", this.onKey)
    this.onHash = () => this.resetCodeHorizontalScroll()
    window.addEventListener("hashchange", this.onHash)
    window.addEventListener("load", this.onHash)
    this.apply()
    this.resetCodeHorizontalScroll()
    document.fonts?.ready?.then(this.onHash)
  }

  disconnect() {
    this.media?.removeEventListener?.("change", this.onMedia)
    document.removeEventListener("keydown", this.onKey)
    window.removeEventListener("hashchange", this.onHash)
    window.removeEventListener("load", this.onHash)
    if (this.hasDialogTarget && this.dialogTarget.open) this.close()
  }

  storage() {
    try { return window.localStorage } catch (_) { return { getItem: () => null, setItem: () => {}, removeItem: () => {} } }
  }

  save() {
    try { this.storage().setItem(KEY, JSON.stringify(this.prefs)) } catch (_) {}
  }

  resolveTheme(choice) {
    const normalized = normalizeTheme(choice)
    if (normalized === "system") return this.media?.matches ? "light" : "dark"
    return normalized
  }

  apply() {
    const root = this.element
    const resolved = this.resolveTheme(this.prefs.theme)
    root.dataset.theme = resolved
    if (this.prefs.cvd === true) root.dataset.cvd = "on"
    else delete root.dataset.cvd
    if (this.prefs.text === "lg" || this.prefs.text === "xl") root.dataset.text = this.prefs.text
    else delete root.dataset.text
    if (this.prefs.reading === true) root.dataset.reading = "on"
    else delete root.dataset.reading
    if (this.prefs.underline === true) root.dataset.underline = "on"
    else delete root.dataset.underline
    if (this.prefs.motion === "reduce" || this.prefs.motion === "full") root.dataset.motion = this.prefs.motion
    else delete root.dataset.motion
    this.syncInlineControls(resolved)
  }

  // Keeps any inline Brand Guide theme/CVD buttons synced with live state.
  syncInlineControls(resolved) {
    const selected = normalizeTheme(this.prefs.theme)
    for (const btn of document.querySelectorAll("[data-display-theme-btn]")) {
      const value = btn.dataset.displayThemeBtn
      btn.setAttribute("aria-pressed", String(value === selected || (selected !== "system" && value === resolved)))
    }
    for (const btn of document.querySelectorAll("[data-display-cvd-btn]")) {
      btn.setAttribute("aria-pressed", String(this.prefs.cvd === true))
    }
  }

  pickTheme(event) {
    const value = normalizeTheme(event.currentTarget?.dataset?.displayThemeBtn)
    this.prefs = { ...this.prefs, theme: value }
    this.save()
    this.apply()
    this.fill()
    this.announce(`${THEME_NAMES[value] || value} theme on.`)
  }

  toggleCvd() {
    this.prefs = { ...this.prefs, cvd: this.prefs.cvd !== true }
    this.save()
    this.apply()
    this.fill()
    this.announce(`Colour-vision safe colours ${this.prefs.cvd ? "on" : "off"}.`)
  }

  // On narrow viewports, jumping to #L12 can horizontally scroll .cvwrap so
  // the start of each line slides under the sticky gutter. Keep scrollLeft at 0.
  resetCodeHorizontalScroll() {
    if (!/^#L\d+(?:-L\d+)?$/.test(window.location.hash)) return
    const reset = () => {
      const wrap = document.querySelector(".cvwrap")
      if (wrap && wrap.scrollLeft > 0) wrap.scrollLeft = 0
    }
    reset()
    requestAnimationFrame(reset)
    setTimeout(reset, 80)
  }

  key(event) {
    if (this.hasDialogTarget && this.dialogTarget.open) {
      if (event.key === "Escape") { event.preventDefault(); this.close() }
      return
    }
    if (event.defaultPrevented || event.repeat || event.isComposing) return
    if (event.metaKey || event.ctrlKey || event.altKey) return
    if (event.target?.closest?.('input, textarea, select, [contenteditable]:not([contenteditable="false"])')) return
    if (this.otherModal()) return

    if (event.code === "Comma" && event.shiftKey) {
      event.preventDefault()
      this.reset()
      return
    }
    if ((event.key === "," || event.code === "Comma") && !event.shiftKey) {
      event.preventDefault()
      this.open()
    }
  }

  open() {
    if (!this.hasDialogTarget || this.dialogTarget.open || this.otherModal()) return
    this.opener = document.activeElement
    this.fill()
    this.dialogTarget.showModal()
    const target = this.formTarget.querySelector('input[name="theme"]:checked') || this.formTarget.querySelector("input, button")
    target?.focus()
  }

  close() {
    if (this.hasDialogTarget && this.dialogTarget.open) this.dialogTarget.close()
  }

  restore() {
    if (this.opener?.isConnected) this.opener.focus()
  }

  outside(event) {
    if (!this.hasDialogTarget || event.target !== this.dialogTarget) return
    const box = this.dialogTarget.getBoundingClientRect()
    if (event.clientX < box.left || event.clientX > box.right || event.clientY < box.top || event.clientY > box.bottom) this.close()
  }

  otherModal() {
    return [...document.querySelectorAll('dialog[open], [aria-modal="true"]')]
      .some((modal) => (!this.hasDialogTarget || modal !== this.dialogTarget) && modal.getClientRects().length > 0)
  }

  fill() {
    if (!this.hasFormTarget) return
    const form = this.formTarget
    const p = this.prefs
    const theme = normalizeTheme(p.theme)
    const text = TEXTS.includes(p.text) ? p.text : "md"
    const motion = MOTIONS.includes(p.motion) ? p.motion : "system"
    for (const radio of form.querySelectorAll('input[name="theme"]')) radio.checked = radio.value === theme
    form.elements.cvd.checked = p.cvd === true
    form.elements.underline.checked = p.underline === true
    for (const radio of form.querySelectorAll('input[name="text"]')) radio.checked = radio.value === text
    form.elements.reading.checked = p.reading === true
    for (const radio of form.querySelectorAll('input[name="motion"]')) radio.checked = radio.value === motion
  }

  change(event) {
    if (!this.hasFormTarget) return
    const form = this.formTarget
    this.prefs = {
      theme: normalizeTheme(form.querySelector('input[name="theme"]:checked')?.value),
      cvd: form.elements.cvd.checked,
      underline: form.elements.underline.checked,
      text: form.querySelector('input[name="text"]:checked')?.value || "md",
      reading: form.elements.reading.checked,
      motion: form.querySelector('input[name="motion"]:checked')?.value || "system"
    }
    this.save()
    this.apply()
    this.announceChange(event?.target)
  }

  reset() {
    this.prefs = {}
    try { this.storage().removeItem(KEY) } catch (_) {}
    this.apply()
    this.fill()
    this.announce("Display reset to defaults: Coop at Night, 100% text, motion matches system.")
  }

  announceChange(control) {
    if (!control) return
    const name = control.name
    if (name === "theme") this.announce(`${THEME_NAMES[control.value] || control.value} theme on.`)
    else if (name === "cvd") this.announce(`Colour-vision safe colours ${control.checked ? "on" : "off"}.`)
    else if (name === "underline") this.announce(`Always underline links ${control.checked ? "on" : "off"}.`)
    else if (name === "text") {
      const pct = { md: "100%", lg: "112%", xl: "125%" }[control.value] || "100%"
      this.announce(`Text size ${pct}.`)
    } else if (name === "reading") this.announce(`Reading comfort spacing ${control.checked ? "on" : "off"}.`)
    else if (name === "motion") this.announce(`Motion set to ${control.value}.`)
  }

  announce(message) {
    if (!this.hasStatusTarget) return
    this.statusTarget.textContent = ""
    requestAnimationFrame(() => { this.statusTarget.textContent = message })
  }
}
