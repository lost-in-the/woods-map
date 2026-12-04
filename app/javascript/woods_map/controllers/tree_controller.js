import { Controller } from "@hotwired/stimulus"

// The file-tree explorer (D-18): fold directories, filter paths in place with
// the matches marked and the counts turned into "3 of 398", collapse to the
// 28px strip and back (persisted per browser), keep the current file in view.
// A folded folder hides everything under it; clearing the filter puts the
// folds back as they were. The status line under the filter says how many
// files match, or that none do. The current value names the page's own file:
// it is marked and its folders opened.
// Keys: ↑ ↓ move, ← → fold, Enter opens, t toggles the strip.
const STORAGE = "woods-map.tree"

export default class extends Controller {
  static targets = ["filter", "row", "head", "status"]
  static values = { current: String }

  connect() {
    this.onKey = this.onKey.bind(this)
    this.element.addEventListener("keydown", this.onKey)
    try { if (localStorage.getItem(STORAGE) === "strip") this.element.classList.add("strip") } catch (_) {}
    this.markCurrent()
    this.applyFolds()
    this.revealCurrent()
  }

  markCurrent() {
    if (!this.currentValue) return
    const current = this.rowTargets.find((row) => row.classList.contains("f") && row.dataset.path === this.currentValue)
    if (!current) return
    current.setAttribute("aria-current", "true")
    this.ancestors(current).forEach((dir) => this.markFold(dir, true))
  }

  // Each row is shown unless a folder above it is folded or the filter left it out.
  applyFolds() {
    let folded = null
    this.rowTargets.forEach((row) => {
      const level = this.level(row)
      if (folded !== null && level <= folded) folded = null
      row.hidden = folded !== null || row.dataset.filtered === "out"
      if (folded === null && row.classList.contains("d") && row.getAttribute("aria-expanded") === "false") folded = level
    })
  }

  markFold(dir, open) {
    dir.setAttribute("aria-expanded", String(open))
    const chevron = dir.querySelector(".c")
    if (chevron) chevron.textContent = open ? "▾" : "▸"
  }

  // Bring the current file into view inside the nearest scrolling box (the
  // sidebar or the sheet) without moving the page itself.
  revealCurrent() {
    const current = this.element.querySelector("[aria-current]")
    if (!current) return
    let box = this.element
    while (box && box !== document.body) {
      const overflow = getComputedStyle(box).overflowY
      if ((overflow === "auto" || overflow === "scroll") && box.scrollHeight > box.clientHeight) break
      box = box.parentElement
    }
    if (!box || box === document.body) return
    const target = current.getBoundingClientRect().top - box.getBoundingClientRect().top + box.scrollTop
    box.scrollTop = Math.max(0, target - box.clientHeight / 2)
  }

  disconnect() {
    this.element.removeEventListener("keydown", this.onKey)
  }

  fold(event) {
    const dir = event.currentTarget
    this.setFold(dir, dir.getAttribute("aria-expanded") !== "true")
  }

  setFold(dir, open) {
    this.markFold(dir, open)
    this.applyFolds()
  }

  filter() {
    const query = this.filterTarget.value.trim().toLowerCase()
    const index = this.ensureIndex()
    const counts = new Map()
    // The folds as they were before the first character, put back on clear.
    if (query !== "" && !this.folds) this.folds = new Map(index.dirs.map((entry) => [entry.row, entry.row.getAttribute("aria-expanded")]))
    let matchedFiles = 0
    for (let i = 0; i < index.entries.length; i += 1) {
      const entry = index.entries[i]
      if (!entry.nameEl) continue
      if (entry.highlighted) {
        entry.nameEl.textContent = entry.nameText
        entry.highlighted = false
      }
      if (!entry.isFile) continue
      const hit = query === "" || entry.lowerPath.includes(query)
      entry.row.dataset.filtered = hit ? "in" : "out"
      if (hit) matchedFiles += 1
      if (hit && query !== "") {
        const at = entry.lowerName.indexOf(query)
        if (at >= 0) {
          entry.nameEl.innerHTML = `${this.escape(entry.nameText.slice(0, at))}<mark>${this.escape(entry.nameText.slice(at, at + query.length))}</mark>${this.escape(entry.nameText.slice(at + query.length))}`
          entry.highlighted = true
        }
        let parent = entry.parentIndex
        while (parent !== -1) {
          const dir = index.entries[parent].row
          let seen = counts.get(dir)
          if (!seen) { seen = new Set(); counts.set(dir, seen) }
          for (let j = 0; j < entry.ownerKeyStrings.length; j += 1) seen.add(entry.ownerKeyStrings[j])
          parent = index.entries[parent].parentIndex
        }
      }
    }
    for (let i = 0; i < index.dirs.length; i += 1) {
      const entry = index.dirs[i]
      const dir = entry.row
      const count = entry.countEl
      if (query === "") {
        dir.dataset.filtered = "in"
        if (count) count.textContent = entry.baseCount
        continue
      }
      // A matching file with no resolved owners still keeps its branch visible.
      const matched = counts.has(dir)
      const hits = counts.get(dir)?.size || 0
      dir.dataset.filtered = matched ? "in" : "out"
      if (count) count.textContent = matched ? `${hits} of ${entry.baseCount}` : entry.baseCount
      if (matched) this.markFold(dir, true)
    }
    if (query === "" && this.folds) {
      this.folds.forEach((state, dir) => this.markFold(dir, state === "true"))
      this.folds = null
    }
    this.applyFolds()
    this.announce(query, matchedFiles)
  }

  ensureIndex() {
    const rows = this.rowTargets
    const key = `${rows.length}:${rows[0]?.dataset?.path || ""}:${rows[rows.length - 1]?.dataset?.path || ""}`
    if (this.treeIndex && this.treeIndex.key === key) return this.treeIndex
    const entries = []
    const dirs = []
    const stack = []
    for (let i = 0; i < rows.length; i += 1) {
      const row = rows[i]
      const level = this.level(row)
      while (stack.length > 0 && stack[stack.length - 1].level >= level) stack.pop()
      const parentIndex = stack.length > 0 ? stack[stack.length - 1].index : -1
      const isFile = row.classList.contains("f")
      const isDir = row.classList.contains("d")
      const nameEl = row.querySelector(".nm")
      const nameText = nameEl ? (nameEl.dataset.name || nameEl.textContent) : ""
      if (nameEl) nameEl.dataset.name = nameText
      const countEl = isDir ? row.querySelector(".ct") : null
      const baseCount = countEl ? (countEl.dataset.count || countEl.textContent) : ""
      if (countEl && !countEl.dataset.count) countEl.dataset.count = baseCount
      let ownerKeyStrings = []
      if (isFile) {
        try {
          ownerKeyStrings = JSON.parse(row.dataset.ownerKeys || "[]").map((identity) => JSON.stringify(identity))
        } catch (_) {
          ownerKeyStrings = []
        }
      }
      const entry = {
        row, level, parentIndex, isFile, isDir, nameEl, nameText,
        lowerName: nameText.toLowerCase(),
        lowerPath: (row.dataset.path || "").toLowerCase(),
        countEl, baseCount, ownerKeyStrings, highlighted: false
      }
      entries.push(entry)
      if (isDir) {
        dirs.push(entry)
        stack.push({ level, index: i })
      }
    }
    this.treeIndex = { key, entries, dirs }
    return this.treeIndex
  }

  announce(query, files) {
    if (!this.hasStatusTarget) return
    this.statusTarget.textContent = query === "" ? "" : (files === 0 ? `No files match “${query}”.` : `${files} ${files === 1 ? "file matches" : "files match"}.`)
  }

  toggleStrip() {
    const strip = this.element.classList.toggle("strip")
    try { localStorage.setItem(STORAGE, strip ? "strip" : "open") } catch (_) {}
    if (!strip) this.revealCurrent()
  }

  onKey(event) {
    if (event.target === this.filterTarget) return
    const row = event.target.closest(".d, .f")
    if (event.key === "t") { this.toggleStrip(); return }
    if (!row) return
    const visible = this.rowTargets.filter((r) => !r.hidden)
    const index = visible.indexOf(row)
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      const next = visible[index + (event.key === "ArrowDown" ? 1 : -1)]
      if (next) { next.focus(); event.preventDefault() }
    } else if ((event.key === "ArrowRight" || event.key === "ArrowLeft") && row.classList.contains("d")) {
      this.setFold(row, event.key === "ArrowRight")
      event.preventDefault()
    }
  }

  ancestors(row) {
    const found = []
    let level = this.level(row)
    let prev = row.previousElementSibling
    while (prev && level > 0) {
      if (prev.classList.contains("d") && this.level(prev) < level) { found.push(prev); level = this.level(prev) }
      prev = prev.previousElementSibling
    }
    return found
  }

  level(row) { return parseInt(row.dataset.level || "0", 10) }

  escape(text) {
    return text.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]))
  }
}
