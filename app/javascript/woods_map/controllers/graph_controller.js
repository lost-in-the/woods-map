import { Controller } from "@hotwired/stimulus"

// The Graph tab's interactive neighbourhood (M5; FR-5, A-1, A-2, A-5).
//
// The page renders the filters, the Pele flowchart and the list equivalent on
// the server; this controller fetches the bounded neighbourhood JSON for the
// same query (identifiers, type, depth, direction and the filters only), draws
// it with the vendored Cytoscape, and hides the flowchart behind a toggle. The
// flowchart stays the no-JavaScript view and the Mermaid export (D-21).
//
// One layout, computed here rather than by a layout library (D-30,
// woods-map#63): the butterfly places this unit alone in the middle, the
// dependents left and the dependencies right in columns by signed traversal
// level, ordered by barycentre sweeps, which is linear in the elements and
// adds almost nothing to the draw. Edges between columns run orthogonally;
// each turns near its busier end, so a hub's edges share one trunk, and the
// edges between the same two units share one path and one label.
//
// Colours are the tokens: each unit type's tint is a --g custom property set
// in map.css on [data-gtype], read through a probe element, so the canvas, the
// legend and the theme agree. Hub and cycle marks come from graph_analysis per
// identifier, not per typed unit, and say so.
//
// Keyboard (A-5): the canvas is one tab stop; arrow keys move the selection
// along the edges in that direction, Enter opens the selected unit's graph,
// Home returns to this unit, + / − zoom and 0 fits. The list below the canvas
// is the screen-reader equivalent; ↑ / ↓ move between its rows and a row in
// focus lights its edge on the canvas.
//
// Guide context (M7): while the guide is ready (pick value), Shift+click (or
// Ctrl / Cmd+click) and Space on the canvas add a unit to, or take it from,
// the set the guide panel sends as context; a "woods-map:graph-pick" event
// carries the set and "woods-map:graph-pick-clear" empties it.
export default class extends Controller {
  static targets = ["panel", "canvas", "facts", "status", "message", "fallback", "flowchart", "positions", "resetLayout", "list", "play", "scrub", "scrubFrom", "scrubTo", "window", "openCode", "lensBar", "lensButtons", "lensKey", "legendNote", "edgePicker", "edgePickerTitle", "edgePickerList", "focusZoom"]
  static values = { url: String, unitUrl: String, codeUrl: String, label: String, generation: Number, cache: String, blast: Array, emphasis: String, flow: Object, timeline: Array, pick: Boolean, fitAll: Boolean }

  static POSITIONS_KEY = "woods-map:graph-positions"
  static POSITIONS_KEPT = 24
  static ASSOCIATIONS = new Set(["belongs_to", "has_many", "has_one", "has_and_belongs_to_many", "through", "polymorphic"])
  static TINT = 0.24
  static BORDER_TINT = 0.58
  static LIGHT_NODES = 120
  static LIGHT_EDGES = 150
  static READABLE_ZOOM = 0.75
  // The direction in the facts line, as the direction control names it (PlainWords::DIRECTION).
  static DIRECTION_WORDS = { both: "both", dependents: "used by", dependencies: "uses" }
  static MAX_ZOOM = 1.6
  static FOCUS_MAX_ZOOM = 1.45
  static FIT_ZOOM = 0.02
  static LENSES = {
    type: {
      key: "type", label: "Type", field: null,
      note: "Position = layout only · tint = unit type · height = PageRank weight · absence reflects this snapshot slice only, not dead code or runtime coverage"
    },
    pagerank: {
      key: "pagerank", label: "Weight", field: "pagerank", scale: "sqrt", unit: "", missing: "not indexed",
      note: "Position = layout only · fill = PageRank weight (low to high, dashed = not indexed) · outlines keep focus/change/flow cues · identifier-scoped in this snapshot"
    },
    churn: {
      key: "churn", label: "Churn", field: "commit_count", scale: "log", unit: "commits in published window", missing: "not recorded in this commit window",
      note: "Position = layout only · fill = commits in published window (low to high, dashed = not recorded) · outlines keep focus/change/flow cues · 0 reflects this published window only (does not by itself establish history availability or inactivity), not dead code or runtime coverage"
    },
    loc: {
      key: "loc", label: "Size", field: "loc", scale: "log", unit: "source-file nonblank LOC", missing: "not indexed",
      note: "Position = layout only · fill = source-file nonblank LOC (low to high, dashed = not indexed; shared across units in the same file) · outlines keep focus/change/flow cues · reflects this snapshot only"
    }
  }

  connect() {
    this.picked = new Map()
    this.onPickClear = () => this.clearPicks()
    if (this.pickValue) document.addEventListener("woods-map:graph-pick-clear", this.onPickClear)
    this.onListKey = this.onListKey.bind(this)
    this.onListFocus = this.onListFocus.bind(this)
    if (this.hasListTarget) {
      this.listTarget.addEventListener("keydown", this.onListKey)
      this.listTarget.addEventListener("focusin", this.onListFocus)
    }
    if (this.hasCanvasTarget) {
      this.canvasTarget.addEventListener("keydown", (event) => this.key(event))
      this.canvasTarget.addEventListener("focus", () => this.select(this.selectedId))
    }
    // The canvas paints with token values read at draw time; a theme or
    // colour-vision switch on the .wm root repaints it from the new tokens.
    const root = this.element.closest(".wm")
    if (root && window.MutationObserver) {
      this.themeObserver = new MutationObserver(() => this.restyle())
      this.themeObserver.observe(root, { attributes: true, attributeFilter: ["data-theme", "data-cvd"] })
    }
    if (this.hasUrlValue && this.urlValue) this.load()
  }

  restyle() {
    if (!this.cy || !this.payload) return
    this.typePalette = this.palette(this.payload.elements.nodes)
    this.cy.batch(() => {
      this.applyLensColors(this.activeLens || "type")
      this.cy.style(this.stylesheet(this.font()))
    })
  }

  disconnect() {
    document.removeEventListener("woods-map:graph-pick-clear", this.onPickClear)
    if (this.flowTimer) clearTimeout(this.flowTimer)
    this.themeObserver?.disconnect()
    if (this.hasListTarget) {
      this.listTarget.removeEventListener("keydown", this.onListKey)
      this.listTarget.removeEventListener("focusin", this.onListFocus)
    }
    this.cy?.destroy()
    this.cy = null
  }

  async load() {
    try {
      // The module loads, and its drawing path warms, while the request is in flight.
      const library = import("cytoscape").then(({ default: cytoscape }) => { this.warm(cytoscape); return cytoscape })
      const response = await fetch(this.urlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) throw new Error(`the neighbourhood endpoint answered ${response.status}`)
      const data = await response.json()
      const cytoscape = await library
      if (document.fonts) await document.fonts.ready
      if (!this.element.isConnected) return
      await this.draw(cytoscape, data)
    } catch (error) {
      this.fail(error)
    }
  }

  // A cold Cytoscape spends most of a first draw compiling its own code. One
  // small graph drawn off screen with the page's stylesheet, in both of its
  // modes, takes that cost while the neighbourhood is still on the network.
  // Cytoscape injects a <style> for its container unless an element with this
  // id exists; the policy (M8) refuses inline style elements, so map.css
  // carries the rule and an inert marker stands in for the injected sheet.
  guardStylesheet() {
    if (document.getElementById("__________cytoscape_stylesheet")) return
    const marker = document.createElement("meta")
    marker.id = "__________cytoscape_stylesheet"
    document.head.appendChild(marker)
  }

  warm(cytoscape) {
    this.guardStylesheet()
    try {
      const host = document.createElement("div")
      host.setAttribute("aria-hidden", "true")
      host.style.cssText = "position:absolute;left:-10000px;top:0;width:200px;height:120px;overflow:hidden"
      this.element.appendChild(host)
      const elements = []
      for (let i = 0; i < 24; i++) {
        elements.push({ group: "nodes", data: { id: `w${i}`, label: `w${i}\nwarm`, w: 80, h: 40, fill: "rgb(0, 0, 0)", border: "rgb(60, 60, 60)" }, position: { x: (i % 6) * 120, y: Math.floor(i / 6) * 60 }, classes: i % 2 ? "detail" : "" })
      }
      for (let i = 1; i < 24; i++) {
        elements.push({ group: "edges", data: { id: `we${i}`, source: `w${i - 1}`, target: `w${i}`, label: "via", turn: -16, off: 20 }, classes: i % 2 ? "detail dep taxi lt" : "assoc" })
      }
      const cy = cytoscape({ container: host, elements, style: this.stylesheet(this.font()), layout: { name: "preset", fit: true }, pixelRatio: 1 })
      cy.renderer().render()
      cy.destroy()
      host.remove()
    } catch (_error) {
      // Warming is an optimisation; the draw does not depend on it.
    }
  }

  // Draw a schema-version-1 response. Resolves once the first frame is on the
  // canvas; the time from data in hand to that frame is kept on the element
  // (data-graph-render-ms) for the performance spec and the testbed probe.
  draw(cytoscape, data) {
    const started = performance.now()
    if (data?.schema_version !== 1) throw new Error("the neighbourhood response has an unknown schema version")
    this.payload = data
    this.panelTarget.hidden = false
    this.show(false)
    if (this.hasPositionsTarget) this.positionsTarget.hidden = false

    const nodes = data.elements.nodes
    const edges = data.elements.edges
    this.byId = new Map(nodes.map((node) => [node.data.id, node.data]))
    this.byEdgeId = new Map(edges.map((edge) => [edge.data.id, edge.data]))
    this.edgesByPair = new Map()
    for (const edge of edges) {
      const key = this.constructor.pairKey(edge.data.source, edge.data.target)
      if (!this.edgesByPair.has(key)) this.edgesByPair.set(key, [])
      this.edgesByPair.get(key).push(edge.data)
    }
    this.byIdentity = new Map(nodes.map((node) => [this.constructor.identity(node.data), node.data.id]))
    this.focusId = nodes.find((node) => node.data.focus)?.data.id || nodes[0]?.data.id
    this.selectedEdgeId = null
    this.previousViewport = null
    this.focusZoomTargetId = null
    this.activeLens = "type"
    this.availableLenses = this.constructor.availableLenses(nodes)
    const hidden = new Map((data.truncation?.boundaries || []).map((b) => [b.node_id, b]))
    const palette = this.palette(nodes)
    this.typePalette = palette
    const font = this.font()
    const ranks = nodes.map((node) => node.data.pagerank).filter((rank) => typeof rank === "number")
    const maxRank = Math.max(0, ...ranks)
    const shortLabels = this.constructor.abbreviateLabels(nodes)
    this.shortLabels = shortLabels

    const elements = []
    for (const node of nodes) {
      const d = node.data
      const meta = [d.type_label || d.type, d.hub ? "key unit" : null, d.cycle ? "cycle" : null, d.bridge_score != null ? "bridge" : null].filter(Boolean).join(" · ")
      const boundary = hidden.get(d.id)
      const more = boundary && boundary.hidden_nodes > 0
        ? `  +${boundary.hidden_nodes} hidden`
        : (boundary && boundary.hidden_edges > 0 ? `  +${boundary.hidden_edges} edges` : "")
      const name = shortLabels.get(d.id) || d.label
      const measureFont = d.focus ? { ...font, css: `bold ${font.css}` } : font
      const width = Math.ceil(Math.max(this.measure(name, measureFont), this.measure(meta + more, measureFont))) + 26
      const weight = maxRank > 0 && typeof d.pagerank === "number" ? Math.sqrt(d.pagerank / maxRank) : 0
      const tone = palette.get(d.type)
      elements.push({
        group: "nodes",
        data: { id: d.id, label: `${meta}${more}\n${name}`, fullLabel: d.label || d.identifier, w: width, h: Math.round(40 + 16 * weight), fill: tone.fill, border: tone.border },
        classes: [d.focus ? "focus" : "", boundary ? "boundary" : ""].join(" ").trim()
      })
    }
    const marks = { elements: performance.now() - started }
    this.canvasTarget.dataset.nodeLabels = elements.map((el) => el.data.label).join(" | ")
    const positions = this.constructor.butterfly(nodes, edges, this.focusId, elements)
    marks.layout = performance.now() - started
    this.butterflyPositions = positions
    // Copies: Cytoscape keeps the object it is given and moves it with the node.
    for (const element of elements) element.position = { ...positions.get(element.data.id) }

    // Names never go away (D-30): the first view is centred on this unit at
    // READABLE_ZOOM or closer, which is also the minimum zoom, and the rest
    // of the neighbourhood is reached by panning. A neighbourhood past
    // LIGHT_NODES units or LIGHT_EDGES edges draws with the lighter renderer
    // settings and plain edges (no arrows, dashes or labels) until one is
    // lit; the status line and the list name every unit and edge.
    const heavy = nodes.length > this.constructor.LIGHT_NODES || edges.length > this.constructor.LIGHT_EDGES
    const fitted = this.constructor.view(this.constructor.extent(elements), [...positions.values()], positions.get(this.focusId) || { x: 0, y: 0 }, this.canvasTarget.clientWidth, this.canvasTarget.clientHeight, this.floor())
    const labelFont = { css: `${font.size - 1.5}px ${font.family}` }
    const offset = (label) => (label ? Math.ceil(this.measure(label, labelFont) / 2) + 10 : 0)
    this.lightEdges = heavy
    this.edgeOffset = offset
    for (const element of elements) element.classes = `${element.classes} detail`.trim()
    const routes = this.constructor.routes(edges, positions, new Map(elements.map((e) => [e.data.id, e.data.w])), this.focusId)
    for (const edge of edges) {
      const d = edge.data
      const route = routes.get(d.id)
      elements.push({
        group: "edges",
        data: { id: d.id, source: d.source, target: d.target, via: d.via, label: route.label, turn: route.turn, off: heavy ? 0 : offset(route.label) },
        classes: [this.constructor.ASSOCIATIONS.has(d.via) ? "assoc" : "dep", heavy ? "" : "detail", route.classes].join(" ").trim()
      })
    }

    this.cy?.destroy()
    this.guardStylesheet()
    this.cy = cytoscape({
      container: this.canvasTarget,
      elements,
      style: this.stylesheet(font),
      layout: { name: "preset", fit: false },
      minZoom: this.floor(),
      maxZoom: this.constructor.MAX_ZOOM,
      userZoomingEnabled: false,
      boxSelectionEnabled: false,
      autoungrabify: false,
      autounselectify: true,
      pixelRatio: heavy ? 1 : "auto",
      textureOnViewport: heavy,
      hideEdgesOnViewport: heavy
    })
    this.cy.viewport(fitted)
    this.cy.on("tap", "node", (event) => {
      const pointer = event.originalEvent
      if (this.pickValue && pointer && (pointer.shiftKey || pointer.ctrlKey || pointer.metaKey)) this.togglePick(event.target.id())
      else this.open(event.target.id())
    })
    this.cy.on("tap", "edge", (event) => this.handleEdgeTap(event))
    this.cy.on("mouseover", "node", (event) => { this.canvasTarget.style.cursor = "pointer"; this.light(event.target) })
    this.cy.on("mouseout", "node", () => { this.canvasTarget.style.cursor = ""; this.restoreLighting() })
    this.cy.on("mouseover", "edge", () => { this.canvasTarget.style.cursor = "pointer" })
    this.cy.on("mouseout", "edge", () => { this.canvasTarget.style.cursor = "" })
    this.cy.on("grab", "node", () => { this.canvasTarget.classList.add("is-grabbing") })
    this.cy.on("free", "node", () => { this.canvasTarget.classList.remove("is-grabbing") })
    this.cy.on("mousedown", (event) => { if (event.target === this.cy) this.canvasTarget.classList.add("is-grabbing") })
    this.cy.on("mouseup", () => { this.canvasTarget.classList.remove("is-grabbing") })
    this.cy.on("dragfree", "node", () => this.remember())
    this.restore()
    this.tint()
    this.overlayFlow()
    this.showScrub()
    this.renderLensBar()
    this.syncLensUI()
    this.closeEdgePicker({ restoreFocus: false })
    this.picked.forEach((_, id) => this.cy.getElementById(id).addClass("pick"))

    marks.cytoscape = performance.now() - started
    this.facts()
    this.select(this.focusId, { announce: false })

    // Cytoscape emits "render" once the frame is on the canvas.
    return new Promise((resolve) => {
      this.cy.one("render", () => {
        const ms = performance.now() - started
        this.timings = { ...marks, frame: ms }
        this.element.dataset.graphRenderMs = ms.toFixed(1)
        // Since navigation began: what a reader waits for, network and warm-up included.
        this.element.dataset.graphReadyMs = performance.now().toFixed(1)
        this.element.dataset.graphDrawn = "true"
        resolve(ms)
      })
      this.cy.forceRender()
    })
  }

  // Columns by signed traversal level from the focus: a unit reached along an
  // outgoing edge sits one column right of the unit it was reached from, one
  // reached along an incoming edge one column left. The focus stands alone
  // in the middle of its column with a clear row above and below; units that
  // land in its column too (a dependency's other dependents, a dependent's
  // other dependencies) split above and below it. Rows follow discovery
  // order, then barycentre sweeps pull each unit toward its neighbours.
  static butterfly(nodes, edges, focusId, elements = []) {
    const size = new Map(elements.filter((e) => e.group === "nodes").map((e) => [e.data.id, [e.data.w || 160, e.data.h || 44]]))
    const out = new Map()
    const inn = new Map()
    const near = new Map()
    for (const { data } of edges) {
      if (!out.has(data.source)) out.set(data.source, [])
      if (!inn.has(data.target)) inn.set(data.target, [])
      out.get(data.source).push(data.target)
      inn.get(data.target).push(data.source)
      for (const [a, b] of [[data.source, data.target], [data.target, data.source]]) {
        if (!near.has(a)) near.set(a, [])
        near.get(a).push(b)
      }
    }
    const column = new Map([[focusId, 0]])
    let frontier = [focusId]
    while (frontier.length) {
      const next = []
      for (const id of frontier) {
        const at = column.get(id)
        for (const target of out.get(id) || []) {
          if (!column.has(target)) { column.set(target, at + 1); next.push(target) }
        }
        for (const source of inn.get(id) || []) {
          if (!column.has(source)) { column.set(source, at - 1); next.push(source) }
        }
      }
      frontier = next
    }
    // Units the returned edges do not connect to the focus (a package filter
    // can leave some) stand in one more column on the right.
    const reach = Math.max(0, ...column.values())
    for (const { data } of nodes) if (!column.has(data.id)) column.set(data.id, reach + 1)

    const columns = new Map()
    for (const { data } of nodes) {
      const c = column.get(data.id)
      if (!columns.has(c)) columns.set(c, [])
      columns.get(c).push(data.id)
    }
    const keys = [...columns.keys()].sort((a, b) => a - b)

    // A tall column wraps into sub-columns (lanes), filled row by row with
    // odd lanes half a row lower, so an edge from an outer lane passes
    // between the units of the lane beside it instead of through them. Two
    // lanes keep every edge clear, so a column takes two until it is 1.25
    // row limits tall; past that it takes a pair of lanes per two row
    // limits, rather than grow far taller than the canvas.
    const gap = 200
    const inner = 21
    const pitch = Math.max(...[...size.values()].map(([, h]) => h), 44) + inner
    const maxRows = Math.max(14, Math.round(Math.sqrt(nodes.length) * 2))
    const lanes = (count) => (count <= maxRows ? 1 : (count <= 2.5 * maxRows ? 2 : 2 * Math.ceil(count / (2 * maxRows))))
    const subs = new Map(keys.map((c) => [c, lanes(columns.get(c).length - (c === 0 ? 1 : 0))]))
    const y = new Map()
    const lane = new Map()
    // The k-th unit of a run of rows, as an offset in rows from the first.
    const at = (k, s) => Math.floor(k / s) + (s > 1 && (k % s) % 2 ? 0.5 : 0)
    const place = (c) => {
      const ids = columns.get(c)
      const s = subs.get(c)
      if (c !== 0) {
        const last = at(ids.length - 1, s)
        ids.forEach((id, i) => { y.set(id, (at(i, s) - last / 2) * pitch); lane.set(id, i % s) })
        return
      }
      const others = ids.filter((id) => id !== focusId)
      const half = Math.floor(others.length / 2)
      const above = others.slice(0, half)
      const below = others.slice(half)
      y.set(focusId, 0)
      lane.set(focusId, -1)
      above.forEach((id, i) => { const k = above.length - 1 - i; y.set(id, -(pitch + inner + at(k, s) * pitch)); lane.set(id, k % s) })
      below.forEach((id, k) => { y.set(id, pitch + inner + at(k, s) * pitch); lane.set(id, k % s) })
      ids.splice(0, ids.length, ...above, focusId, ...below)
    }
    for (const c of keys) place(c)
    const mean = (id, toward) => {
      const linked = (near.get(id) || []).filter((other) => toward.includes(column.get(other)))
      return linked.length ? linked.reduce((sum, other) => sum + y.get(other), 0) / linked.length : y.get(id)
    }
    const metaById = new Map(nodes.map(({ data }) => [data.id, data]))
    const compareNodeId = (a, b) => {
      const da = metaById.get(a), db = metaById.get(b)
      const ia = da?.identifier || a, ib = db?.identifier || b
      if (ia !== ib) return ia < ib ? -1 : 1
      const ta = da?.type || "", tb = db?.type || ""
      if (ta !== tb) return ta < tb ? -1 : 1
      return a < b ? -1 : (a > b ? 1 : 0)
    }
    const sweep = (order, both) => {
      for (const c of order) {
        if (!columns.has(c)) continue
        const toward = c === 0 ? [-1, 1] : (both ? [c - 1, c + 1] : [c > 0 ? c - 1 : c + 1])
        const ids = c === 0 ? columns.get(c).filter((id) => id !== focusId) : columns.get(c)
        const centre = new Map(ids.map((id) => [id, mean(id, toward)]))
        ids.sort((a, b) => centre.get(a) - centre.get(b) || y.get(a) - y.get(b) || compareNodeId(a, b))
        if (c === 0) columns.set(0, [...ids, focusId])
        place(c)
      }
    }
    const outward = keys.filter((c) => c !== 0).sort((a, b) => Math.abs(a) - Math.abs(b))
    sweep(outward, false)
    sweep([0], true)
    sweep(outward, true)
    sweep([...outward].reverse(), true)
    sweep(outward, false)

    // Columns are contiguous on each side of the focus, so each sits beside
    // the previous one; the first sub-column is the one nearest the focus.
    const unit = new Map(keys.map((c) => [c, Math.max(...columns.get(c).map((id) => (size.get(id) || [160])[0]))]))
    const w = (c) => (unit.has(c) ? subs.get(c) * unit.get(c) + (subs.get(c) - 1) * inner : 0)
    const x = new Map([[0, 0]])
    for (const c of keys.filter((k) => k > 0)) x.set(c, x.get(c - 1) + w(c - 1) / 2 + gap + w(c) / 2)
    for (const c of keys.filter((k) => k < 0).reverse()) x.set(c, x.get(c + 1) - w(c + 1) / 2 - gap - w(c) / 2)
    const positions = new Map()
    // Each unit's column extent, for the edge routes' trunks.
    positions.spans = new Map()
    for (const c of keys) {
      const step = unit.get(c) + inner
      const span = [x.get(c) - w(c) / 2, x.get(c) + w(c) / 2]
      for (const id of columns.get(c)) {
        positions.spans.set(id, span)
        const j = lane.get(id)
        if (j < 0 || subs.get(c) === 1) { positions.set(id, { x: x.get(c), y: y.get(id) }); continue }
        const offset = (j - (subs.get(c) - 1) / 2) * step
        positions.set(id, { x: x.get(c) + (c < 0 ? -offset : offset), y: y.get(id) })
      }
    }
    return positions
  }

  // Edge routes for the butterfly (D-30). Edges between the same two units
  // share one path and one label that names every mechanism on it. An edge
  // between columns turns near its busier end, the end with more partners
  // on that side, so a hub's edges bundle into one trunk just outside the
  // hub's column; the hubs of a column side take turns at the distance, so
  // neighbouring trunks stay apart. The label sits on the other end's own segment, or, when that end
  // is shared too, shows only while the edge is lit. Returns per edge id the
  // classes, the label ("" on all but the first edge of a pair) and the
  // taxi-turn in pixels (negative counts from the target).
  static routes(edges, positions, widths, focusId) {
    const BASE = 14
    const STEP = 7
    const SLOTS = 6
    const pairs = new Map()
    for (const { data } of edges) {
      const key = data.source < data.target ? `${data.source} ${data.target}` : `${data.target} ${data.source}`
      if (!pairs.has(key)) pairs.set(key, [])
      pairs.get(key).push(data)
    }
    const at = (id) => positions.get(id) || { x: 0, y: 0 }
    const span = (id) => positions.spans?.get(id) || [at(id).x, at(id).x]
    const across = (a, b) => a !== b && at(a).x !== at(b).x
    const side = (id, other) => `${id}${at(other).x < at(id).x ? "<" : ">"}`
    const fan = new Map()
    for (const [first] of pairs.values()) {
      if (!across(first.source, first.target)) continue
      for (const [id, other] of [[first.source, first.target], [first.target, first.source]]) fan.set(side(id, other), (fan.get(side(id, other)) || 0) + 1)
    }
    const centre = at(focusId).x
    const hubOf = new Map()
    const trunks = new Map()
    for (const [key, [first]] of pairs) {
      if (!across(first.source, first.target)) continue
      const [a, b] = [first.source, first.target]
      const fa = fan.get(side(a, b))
      const fb = fan.get(side(b, a))
      const inward = Math.abs(at(a).x - centre) <= Math.abs(at(b).x - centre)
      const hub = fa > fb || (fa === fb && inward) ? a : b
      const other = hub === a ? b : a
      hubOf.set(key, hub)
      const trunk = side(hub, other)
      if (!trunks.has(trunk)) trunks.set(trunk, { x: at(hub).x, y: at(hub).y, hub, side: trunk.slice(-1) })
    }
    // Hubs on the same side of the same column take turns, top to bottom.
    const slot = new Map()
    const lines = new Map()
    for (const [trunk, t] of trunks) {
      const line = `${span(t.hub).join(" ")}${t.side}`
      if (!lines.has(line)) lines.set(line, [])
      lines.get(line).push([trunk, t.y])
    }
    for (const list of lines.values()) {
      list.sort((p, q) => p[1] - q[1] || (p[0] < q[0] ? -1 : (p[0] > q[0] ? 1 : 0)))
        .forEach(([trunk], i) => slot.set(trunk, i % SLOTS))
    }

    const routes = new Map()
    for (const [key, group] of pairs) {
      const label = this.pairLabel(group)
      const [first] = group
      if (!across(first.source, first.target)) {
        group.forEach((data, i) => routes.set(data.id, { classes: "", label: i ? "" : label, turn: 0 }))
        continue
      }
      const hub = hubOf.get(key)
      const leaf = hub === first.source ? first.target : first.source
      const space = Math.abs(at(hub).x - at(leaf).x) - ((widths.get(hub) || 0) + (widths.get(leaf) || 0)) / 2
      // From the hub's border to its column's edge on the leaf's side, then the slot.
      const edge = at(leaf).x < at(hub).x ? at(hub).x - (widths.get(hub) || 0) / 2 - span(hub)[0] : span(hub)[1] - at(hub).x - (widths.get(hub) || 0) / 2
      const own = span(hub) === span(leaf)
      const distance = own ? space / 2 : Math.max(10, Math.min(edge + BASE + slot.get(side(hub, leaf)) * STEP, space - 10))
      const loud = fan.get(side(leaf, hub)) === 1
      group.forEach((data, i) => {
        const end = !loud ? "quiet" : (leaf === data.source ? "ls" : "lt")
        routes.set(data.id, { classes: `taxi ${end}`, label: i ? "" : label, turn: hub === data.source ? distance : -distance })
      })
    }
    return routes
  }

  // One label for the edges between two units: the mechanism, with a count
  // when it repeats, or the first mechanisms and how many more.
  // One label for the edges between two units, in plain words (PlainWords): the
  // published mechanism's via_label, the raw via only when the label is absent.
  static pairLabel(group) {
    const vias = [...new Set(group.map((data) => data.via_label || data.via))].sort((a, b) => (a < b ? -1 : (a > b ? 1 : 0)))
    if (vias.length === 1) return group.length > 1 ? `${vias[0]} ×${group.length}` : vias[0]
    const two = `${vias[0]}, ${vias[1]}`
    if (vias.length === 2 && two.length <= 24) return two
    return `${vias[0]} +${vias.length - 1}`
  }

  static pairKey(source, target) {
    return source < target ? `${source}\u0000${target}` : `${target}\u0000${source}`
  }

  static availableLenses(nodes) {
    const lenses = ["type"]
    for (const key of ["pagerank", "churn", "loc"]) {
      const field = this.LENSES[key].field
      if (nodes.some(({ data }) => typeof data?.[field] === "number" && Number.isFinite(data[field]))) {
        lenses.push(key)
      }
    }
    return lenses
  }

  // Deterministic namespace/path abbreviation: preserves the distinguishing
  // leaf identifier (never truncating from the right over a namespace prefix)
  // and disambiguates collisions across drawn nodes. Full identifiers stay in
  // node data, status announcements and the edge list.
  static abbreviateLabels(nodes, maxLength = 44) {
    const fullOf = (d) => String(d.label || d.identifier || "")
    const resolved = new Map()
    const byShort = new Map()
    for (const { data } of nodes) {
      const short = this.abbreviateOne(fullOf(data), maxLength)
      resolved.set(data.id, short)
      if (!byShort.has(short)) byShort.set(short, [])
      byShort.get(short).push(data)
    }
    const lockedIds = new Set()
    for (const group of byShort.values()) {
      const distinctFull = new Set(group.map(fullOf))
      if (distinctFull.size < 2) {
        for (const d of group) lockedIds.add(d.id)
      }
    }
    for (const group of byShort.values()) {
      const distinctFull = new Set(group.map(fullOf))
      if (distinctFull.size < 2) continue
      for (const [id, label] of this.disambiguateGroup(group, maxLength)) {
        resolved.set(id, label)
      }
    }
    // Global uniqueness pass: ensure no two nodes with distinct full identifiers
    // share a resolved label, including cross-group collisions and collisions with
    // originally unique labels.
    for (let pass = 0; pass < 3; pass += 1) {
      const byResolved = new Map()
      for (const { data } of nodes) {
        const label = resolved.get(data.id)
        if (!byResolved.has(label)) byResolved.set(label, [])
        byResolved.get(label).push(data)
      }
      const collisions = [...byResolved.entries()].filter(([, group]) => new Set(group.map(fullOf)).size >= 2)
      if (!collisions.length) break
      const taken = new Set(resolved.values())
      for (const [label, group] of collisions) {
        const locked = group.filter((d) => lockedIds.has(d.id))
        const mutable = locked.length ? group.filter((d) => !lockedIds.has(d.id)) : group
        const groupTaken = new Set(taken)
        if (!locked.length) groupTaken.delete(label)
        for (const [id, next] of this.disambiguateGroup(mutable, maxLength, groupTaken, resolved)) {
          resolved.set(id, next)
          taken.add(next)
        }
      }
    }
    return resolved
  }

  static abbreviateOne(full, maxLength = 44) {
    if (full.length <= maxLength) return full
    if (full.includes("::")) {
      const parts = full.split("::")
      const leaf = parts[parts.length - 1]
      for (let keep = parts.length - 1; keep >= 1; keep -= 1) {
        const prefix = parts.slice(0, parts.length - keep).map((part) => part.slice(0, 1))
        const candidate = [...prefix, ...parts.slice(parts.length - keep)].join("::")
        if (candidate.length <= maxLength) return candidate
      }
      if (leaf.length + 3 <= maxLength) return `…::${leaf}`
      const avail = Math.max(8, maxLength - 4)
      const head = Math.ceil(avail / 2)
      const tail = avail - head
      return `…::${leaf.slice(0, head)}…${leaf.slice(-tail)}`
    }
    if (full.includes("/")) {
      const verbMatch = full.match(/^([A-Z]+ )(\/.*)$/)
      const prefix = verbMatch ? verbMatch[1] : ""
      const rest = verbMatch ? verbMatch[2] : full
      const leadingSlash = rest.startsWith("/") ? "/" : ""
      const parts = rest.replace(/^\/+/, "").split("/").filter(Boolean)
      if (parts.length > 1) {
        const leaf = parts[parts.length - 1]
        for (let keep = parts.length - 1; keep >= 1; keep -= 1) {
          const headParts = parts.slice(0, parts.length - keep).map((part) => part.slice(0, 1))
          const candidate = `${prefix}${leadingSlash}${[...headParts, ...parts.slice(parts.length - keep)].join("/")}`
          if (candidate.length <= maxLength) return candidate
        }
        const shortLeaf = `${prefix}${leadingSlash}…/${leaf}`
        if (shortLeaf.length <= maxLength) return shortLeaf
      }
    }
    const head = Math.ceil((maxLength - 1) / 2)
    const tail = maxLength - 1 - head
    return `${full.slice(0, head)}…${full.slice(-tail)}`
  }

  static disambiguateGroup(group, maxLength = 44, taken = null, current = null) {
    const resolved = new Map()
    const fullOf = (d) => String(d.label || d.identifier || "")
    const sep = group.length > 1 && group.every((d) => fullOf(d).includes("::"))
      ? "::"
      : (group.length > 1 && group.every((d) => fullOf(d).includes("/")) ? "/" : null)
    if (sep) {
      const split = group.map((d) => ({ d, parts: fullOf(d).split(sep) }))
      const maxDepth = Math.max(...split.map((item) => item.parts.length))
      let diffFromRight = -1
      for (let offset = 2; offset <= maxDepth; offset += 1) {
        const values = new Set(split.map((item) => item.parts[item.parts.length - offset] || ""))
        if (values.size > 1) { diffFromRight = offset; break }
      }
      if (diffFromRight > 0) {
        for (const { d, parts } of split) {
          const idx = Math.max(0, parts.length - diffFromRight)
          const leaf = parts[parts.length - 1]
          const seg = parts[idx]
          let candidate = idx === parts.length - 2
            ? `${idx > 0 ? `…${sep}` : ""}${seg}${sep}${leaf}`
            : `${idx > 0 ? `…${sep}` : ""}${seg}${sep}…${sep}${leaf}`
          if (candidate.length > maxLength) {
            const room = Math.max(6, maxLength - leaf.length - sep.length - 4)
            candidate = `…${sep}${seg.slice(0, room)}…${sep}${leaf}`
          }
          resolved.set(d.id, candidate)
        }
        const counts = new Map()
        for (const val of resolved.values()) counts.set(val, (counts.get(val) || 0) + 1)
        const allDistinct = [...counts.values()].every((c) => c === 1)
        const noneTaken = !taken || [...resolved.values()].every((val) => !taken.has(val))
        if (allDistinct && noneTaken) return resolved
      }
    }
    const sorted = [...group].sort((a, b) => (fullOf(a) < fullOf(b) ? -1 : (fullOf(a) > fullOf(b) ? 1 : (a.id < b.id ? -1 : 1))))
    const typesDiffer = sorted.length > 1 && new Set(sorted.map((d) => d.type_label || d.type)).size === sorted.length
    const used = new Set()
    const fitSuffix = (base, suffix) => (
      base.length + suffix.length <= maxLength
        ? `${base}${suffix}`
        : `${base.slice(0, Math.max(8, maxLength - suffix.length - 1))}…${suffix}`
    )
    sorted.forEach((d, idx) => {
      const base = resolved.get(d.id) || current?.get(d.id) || this.abbreviateOne(fullOf(d), maxLength)
      let candidate = null
      if (typesDiffer) {
        const typed = fitSuffix(base, ` (${d.type_label || d.type})`)
        if (!taken?.has(typed) && !used.has(typed)) candidate = typed
      }
      let n = idx + 1
      while (!candidate) {
        const numbered = fitSuffix(base, ` #${n}`)
        if (!taken?.has(numbered) && !used.has(numbered)) candidate = numbered
        n += 1
      }
      used.add(candidate)
      resolved.set(d.id, candidate)
    })
    return resolved
  }

  // Bounded focus magnification scale for narrow/touch screens: fits the
  // selected card (including rendered label bounds) inside the available
  // canvas width with margin for incident edges, capped at FOCUS_MAX_ZOOM
  // (1.45×, clamped to MAX_ZOOM) and scaling down for wide cards rather than
  // forcing a minimum zoom that clips on 390px viewports.
  static focusScale(canvasWidth, nodeWidth) {
    const width = Math.max(1, canvasWidth || 390)
    const margin = Math.min(48, Math.floor(width * 0.2))
    const usable = Math.max(1, width - margin)
    const targetWidth = Math.max(1, nodeWidth || 160)
    const raw = usable / targetWidth
    return Math.min(this.MAX_ZOOM, this.FOCUS_MAX_ZOOM, Math.max(this.FIT_ZOOM, raw))
  }

  static pointToSegmentDistance(px, py, x1, y1, x2, y2) {
    const dx = x2 - x1
    const dy = y2 - y1
    const lenSq = dx * dx + dy * dy
    if (lenSq === 0) return Math.hypot(px - x1, py - y1)
    const t = Math.max(0, Math.min(1, ((px - x1) * dx + (py - y1) * dy) / lenSq))
    return Math.hypot(px - (x1 + t * dx), py - (y1 + t * dy))
  }

  // Sample Cytoscape's chained quadratic Bézier curve (used by self-loops,
  // bezier and multibezier edges) from its public rendered endpoints and
  // control points. Intermediate join points sit halfway between consecutive
  // control points, matching the vendored renderer's quadraticCurveTo loop.
  static sampleQuadraticChain(src, controls, tgt, stepsPerSegment = 12) {
    const pts = [src]
    let start = src
    for (let i = 0; i < controls.length; i += 1) {
      const ctrl = controls[i]
      const end = i + 1 < controls.length
        ? { x: (ctrl.x + controls[i + 1].x) / 2, y: (ctrl.y + controls[i + 1].y) / 2 }
        : tgt
      for (let s = 1; s <= stepsPerSegment; s += 1) {
        const t = s / stepsPerSegment
        const u = 1 - t
        pts.push({
          x: u * u * start.x + 2 * u * t * ctrl.x + t * t * end.x,
          y: u * u * start.y + 2 * u * t * ctrl.y + t * t * end.y
        })
      }
      start = end
    }
    return pts
  }

  stylesheet(font) {
    const t = this.tokens()
    const mod = this.rgb(t.mod), panel = this.rgb(t.panel)
    const changedFill = mod && panel ? this.mix(mod, panel, 0.22) : t.panel
    const select = this.rgb(t.select)
    const focusFill = select && panel ? this.mix(select, panel, 0.24) : t.panel
    const lift = -Math.round(font.size * 0.75)
    return [
      { selector: "node", style: {
        shape: "round-rectangle", width: "data(w)", height: "data(h)",
        "background-color": "data(fill)", "border-width": 1.25, "border-color": "data(border)"
      } },
      { selector: "node.detail, node.sel", style: {
        label: "data(label)", "text-wrap": "wrap", "text-valign": "center", "text-halign": "center",
        color: t.text, "font-family": font.family, "font-size": font.size, "line-height": 1.5,
        "min-zoomed-font-size": 6
      } },
      // This unit: alone in the middle of its column, filled with the
      // selection hue, a heavier ring and a bold name.
      { selector: "node.focus", style: { "background-color": focusFill, "border-color": t.select, "border-width": 3, color: t.bright, "font-weight": "bold" } },
      { selector: "node.boundary", style: { "border-style": "dashed" } },
      // In metric lenses only, dashes are reserved for unknown metrics; known
      // boundary nodes switch to solid while keeping their +hidden label text.
      { selector: "node.metric-lens.boundary", style: { "border-style": "solid" } },
      { selector: "node.metric-unknown, node.metric-lens.boundary.metric-unknown", style: { "border-style": "dashed" } },
      { selector: "node.br1", style: { "border-color": t.hot, "border-width": 2.5 } },
      { selector: "node.br2", style: { "border-color": t.mod, "border-width": 2 } },
      { selector: "node.chg", style: { "background-color": changedFill, "border-color": t.mod, "border-width": 2.5, color: t.bright } },
      { selector: "node.tl", style: { "background-color": changedFill, "border-color": t.mod, "border-width": 2.5, color: t.bright } },
      { selector: "node.flow", style: { "border-color": t.link, "border-width": 2.5 } },
      { selector: "node.flowcur", style: { "border-color": t.link, "border-width": 4, "overlay-color": t.link, "overlay-opacity": 0.16, "overlay-padding": 5, color: t.bright } },
      { selector: "node.sel", style: { "border-color": t.select, "border-width": 3, "overlay-color": t.select, "overlay-opacity": 0.12, "overlay-padding": 4, color: t.bright } },
      // Keep changed/timeline border hue when selected while selection retains its overlay and width.
      { selector: "node.sel.chg, node.sel.tl", style: { "border-color": t.mod } },
      { selector: "node.pick", style: { "border-style": "double", "border-color": t.select, "border-width": 5 } },
      // Explicit metric-lens fill precedence (D-32): when a metric lens is active,
      // fill always encodes the active metric (or neutral panel for unknown), while
      // focus, selection, blast/change, timeline and flow keep their border/overlay cues.
      { selector: "node.metric-lens", style: { "background-color": "data(fill)" } },
      { selector: "edge", style: { width: 1, "line-color": t.dim, "curve-style": "haystack", "haystack-radius": 0 } },
      { selector: "edge.detail", style: {
        "target-arrow-color": t.dim, "target-arrow-shape": "triangle", "arrow-scale": 0.8,
        "curve-style": "bezier", "font-family": font.family, "font-size": font.size - 1.5,
        color: t.mut, "text-background-color": t.bg, "text-background-opacity": 1, "text-background-padding": 2,
        "min-zoomed-font-size": 8, label: "data(label)"
      } },
      { selector: "edge.detail.dep", style: { "line-style": "dashed", "line-dash-pattern": [4, 3] } },
      // A label sits on the outer unit's own segment (ls, lt), just above the
      // line since end labels take no backing; where both ends are shared it
      // shows mid-edge, backed, only while the edge is lit (quiet).
      { selector: "edge.taxi", style: { "curve-style": "taxi", "taxi-direction": "horizontal", "taxi-turn": "data(turn)", "taxi-turn-min-distance": 4 } },
      { selector: "edge.detail.ls", style: { label: "", "source-label": "data(label)", "source-text-offset": "data(off)", "source-text-margin-y": lift } },
      { selector: "edge.detail.lt", style: { label: "", "target-label": "data(label)", "target-text-offset": "data(off)", "target-text-margin-y": lift } },
      { selector: "edge.detail.quiet", style: { label: "" } },
      // A loop's step grows with its node: on the tallest (heaviest) nodes a
      // fixed 72px put the control points inside the node and Cytoscape
      // refused to draw the loop (a self redirect_to, seen at depth 1).
      { selector: "edge:loop", style: { "curve-style": "bezier", "target-arrow-shape": "triangle", "target-arrow-color": t.dim, "loop-direction": "-45deg", "loop-sweep": "-60deg", "control-point-step-size": (edge) => Math.max(72, Math.round(edge.source().height() * 2)) } },
      { selector: "edge.flow", style: { width: 2.5, "line-color": t.link, "target-arrow-color": t.link, "z-index": 9 } },
      { selector: "edge.flowcur", style: { width: 4, "line-color": t.link, "target-arrow-color": t.link, color: t.bright, "z-index": 11 } },
      { selector: "edge.lit", style: { width: 2, "line-color": t.select, "target-arrow-color": t.select, color: t.bright, "z-index": 10 } },
      { selector: "edge.detail.quiet.lit", style: { label: "data(label)" } }
    ]
  }

  // Layout stability (A-3): positions the reader dragged are kept in this
  // browser per generation and query, so a revisit does not reshuffle; a
  // new generation starts from the computed layout again, which is itself
  // deterministic. Storage is a convenience: every
  // read and write may fail and the page draws the same without it.
  positionsKey() {
    return this.hasCacheValue && this.cacheValue ? `${this.constructor.POSITIONS_KEY}:${this.cacheValue}` : null
  }

  remember() {
    const key = this.positionsKey()
    if (!key || !this.cy) return
    const positions = {}
    this.cy.nodes().forEach((node) => { const p = node.position(); positions[node.id()] = [Math.round(p.x), Math.round(p.y)] })
    try {
      const storage = window.localStorage
      const index = JSON.parse(storage.getItem(this.constructor.POSITIONS_KEY) || "[]").filter((k) => k !== key)
      index.push(key)
      while (index.length > this.constructor.POSITIONS_KEPT) storage.removeItem(index.shift())
      storage.setItem(key, JSON.stringify(positions))
      storage.setItem(this.constructor.POSITIONS_KEY, JSON.stringify(index))
      this.element.dataset.graphPositions = "kept"
    } catch (_error) { /* storage is a convenience */ }
    if (this.hasResetLayoutTarget) this.resetLayoutTarget.hidden = false
  }

  restore() {
    const key = this.positionsKey()
    if (!key || !this.cy) return false
    let positions = null
    try { positions = JSON.parse(window.localStorage.getItem(key) || "null") } catch (_error) { return false }
    if (!positions || !this.cy.nodes().every((node) => Array.isArray(positions[node.id()]))) return false
    this.cy.nodes().positions((node) => ({ x: positions[node.id()][0], y: positions[node.id()][1] }))
    this.fit()
    this.element.dataset.graphPositions = "restored"
    if (this.hasResetLayoutTarget) this.resetLayoutTarget.hidden = false
    return true
  }

  forget() {
    const key = this.positionsKey()
    try { if (key) window.localStorage.removeItem(key) } catch (_error) { /* storage is a convenience */ }
    delete this.element.dataset.graphPositions
    if (this.hasResetLayoutTarget) {
      if (document.activeElement === this.resetLayoutTarget) {
        const fallbackFocus = this.panelTarget.querySelector(".dia-zoom button") || this.canvasTarget
        fallbackFocus?.focus({ preventScroll: true })
      }
      this.resetLayoutTarget.hidden = true
    }
    if (!this.cy) return
    const positions = this.butterflyPositions
    this.cy.nodes().positions((node) => ({ ...positions.get(node.id()) }))
    this.fit()
    if (this.hasStatusTarget) this.statusTarget.textContent = "Layout reset to automatic positions."
  }

  // Blast radius tint (E-9): units a change to this one reaches, from the
  // page's WoodsMap::BlastRadius over the same generation. On the impact
  // page's range Graph tab (emphasis "range") distance 0 marks the units
  // Woods' report records as changed, and the rest are what it reached (E-3).
  tint() {
    if (!this.cy || !this.hasBlastValue || !this.blastValue.length) return
    const distance = new Map(this.blastValue.map((unit) => [`${unit.type}\u0000${unit.identifier}`, unit.distance]))
    let drawn = 0
    this.cy.batch(() => {
      this.cy.nodes().forEach((node) => {
        const d = this.byId.get(node.id())
        const hops = d && distance.get(`${d.type}\u0000${d.identifier}`)
        if (hops == null) return
        drawn += 1
        node.addClass(hops === 0 ? "chg" : (hops === 1 ? "br1" : "br2"))
      })
    })
    this.blastDrawn = drawn
    this.facts()
  }

static identity(d) {
  return `${d.type}\u0000${d.identifier}`
}

// Flow overlay (A-4): the selected flow's drawn steps, in document order,
// and the drawn edge that reached each, outlined in the link colour. Steps
// the canvas cannot show are in the page's flow list, not drawn here.
overlayFlow() {
  this.flowSteps = []
  if (!this.cy || !this.hasFlowValue || !Array.isArray(this.flowValue?.steps)) return
  const id = (pair) => pair && this.byIdentity.get(this.constructor.identity({ identifier: pair[0], type: pair[1] }))
  for (const step of this.flowValue.steps) {
    const node = this.byIdentity.get(this.constructor.identity(step))
    if (!node) continue
    const source = id(step.from), target = id(step.to)
    const edge = source && target ? this.cy.edges().filter((e) => e.source().id() === source && e.target().id() === target).first() : null
    this.flowSteps.push({ ...step, node, edge: edge?.nonempty() ? edge : null })
  }
  this.cy.batch(() => {
    for (const step of this.flowSteps) {
      this.cy.getElementById(step.node).addClass("flow")
      step.edge?.addClass("flow")
    }
  })
  this.facts()
}

// Walks the flow one step at a time, lighting each unit and the edge that
// reached it and naming it in the status line and the flow list. With
// reduced motion the whole path is lit at once and named in one line.
playFlow() {
  if (!this.cy || !this.flowSteps?.length) return
  this.stopFlow()
  const total = this.flowValue.total || this.flowSteps.length
  const name = (step) => `${step.position}. ${step.identifier}`
  const motion = document.body?.dataset?.motion
  const reduceMotion = motion === "reduce" || (motion !== "full" && window.matchMedia?.("(prefers-reduced-motion: reduce)").matches)
  if (reduceMotion) {
    this.cy.batch(() => this.flowSteps.forEach((step) => this.lightStep(step, false)))
    this.statusTarget.textContent = `Flow ${this.flowValue.entry_point}, ${this.flowSteps.length} of ${total} steps drawn: ${this.flowSteps.map(name).join(" → ")}`
    return
  }
  let index = 0
  const show = () => {
    const step = this.flowSteps[index]
    this.lightStep(step, true)
    this.announce(step.node, `flow ${this.flowValue.entry_point}, step ${step.position} of ${total}`)
    index += 1
    if (index >= this.flowSteps.length) { this.flowTimer = null; return }
    this.flowTimer = setTimeout(show, 900)
  }
  show()
}

lightStep(step, only) {
  if (only) this.cy.elements(".flowcur").removeClass("flowcur")
  this.cy.getElementById(step.node).addClass("flowcur")
  step.edge?.addClass("flowcur")
  this.element.querySelectorAll("tr[data-flow-step]").forEach((row) => {
    if (only) row.classList.toggle("focus", row.dataset.flowStep === String(step.position))
    else if (row.dataset.flowStep === String(step.position)) row.classList.add("focus")
  })
}

stopFlow() {
  if (this.flowTimer) clearTimeout(this.flowTimer)
  this.flowTimer = null
  this.cy?.elements(".flowcur").removeClass("flowcur")
}

// Timeline (A-6): with a script the window of commits is scrubbed with two
// range inputs, oldest first, and the units its commits touched are filled
// in the modified hue; the commit list names them without a script.
showScrub() {
  if (!this.hasScrubTarget || !this.hasTimelineValue || !this.timelineValue.length) return
  this.scrubTarget.hidden = false
}

scrub() {
  let from = Number(this.scrubFromTarget.value), to = Number(this.scrubToTarget.value)
  if (from > to) [from, to] = [to, from]
  this.tintWindow(from, to)
}

pickCommit(event) {
  const index = Number(event.currentTarget.dataset.commit)
  if (!Number.isInteger(index)) return
  this.scrubFromTarget.value = index
  this.scrubToTarget.value = index
  this.tintWindow(index, index)
}

pickPreset(event) {
  if (!this.hasScrubTarget || !this.hasTimelineValue || !this.timelineValue.length) return
  const count = Number(event.currentTarget.dataset.count)
  const last = this.timelineValue.length - 1
  const from = Number.isInteger(count) && count > 0 ? Math.max(0, last - count + 1) : 0
  this.scrubFromTarget.value = from
  this.scrubToTarget.value = last
  this.tintWindow(from, last)
}

clearWindow() {
  if (!this.hasScrubTarget) return
  this.scrubFromTarget.value = 0
  this.scrubToTarget.value = this.timelineValue.length - 1
  this.cy?.nodes(".tl").removeClass("tl")
  this.element.querySelectorAll("tr[data-commit].focus").forEach((row) => row.classList.remove("focus"))
  this.windowTarget.textContent = "Move the window to tint the units its commits touched."
  this.windowDrawn = null
}

tintWindow(from, to) {
  const commits = this.timelineValue.slice(from, to + 1)
  if (!commits.length) return
  const touched = new Set(commits.flatMap((commit) => commit.units.map((unit) => this.constructor.identity(unit))))
  let drawn = 0
  this.cy?.batch(() => {
    this.cy.nodes(".tl").removeClass("tl")
    this.cy.nodes().forEach((node) => {
      const d = this.byId.get(node.id())
      if (d && touched.has(this.constructor.identity(d))) { node.addClass("tl"); drawn += 1 }
    })
  })
  this.element.querySelectorAll("tr[data-commit]").forEach((row) => {
    const index = Number(row.dataset.commit)
    row.classList.toggle("focus", index >= from && index <= to)
  })
  const first = commits[0], last = commits[commits.length - 1]
  const span = first === last ? `${first.sha}, ${first.date}, ${first.message}` : `${commits.length} commits, ${first.date} to ${last.date}`
  this.windowDrawn = drawn
  this.windowTarget.textContent = `${span}: ${drawn} ${drawn === 1 ? "unit" : "units"} drawn changed`
}

  fit() {
    if (!this.cy) return
    this.previousViewport = null
    this.focusZoomTargetId = null
    this.cy.minZoom(this.floor())
    const focus = this.cy.getElementById(this.focusId)
    if (!focus.nonempty()) { this.cy.fit(undefined, 21); this.syncFocusZoom(false); return }
    const box = this.cy.nodes().boundingBox({ includeLabels: false, includeOverlays: false })
    this.cy.viewport(this.constructor.view(box, this.cy.nodes().map((node) => node.position()), focus.position(), this.cy.width(), this.cy.height(), this.floor()))
    this.syncFocusZoom(false)
  }

  // Bounded focus magnification for narrow/touch screens: centres on the
  // selected unit at a width-fitted scale (including rendered label bounds,
  // capped at FOCUS_MAX_ZOOM) with incident-edge margin, toggling back to the
  // previous viewport.
  focusZoom() {
    if (!this.cy) return
    if (this.focusZoomActive) {
      const previous = this.previousViewport
      this.previousViewport = null
      this.focusZoomTargetId = null
      this.cy.minZoom(this.floor())
      if (previous) {
        this.cy.viewport(previous)
        this.syncFocusZoom(false)
        if (this.hasStatusTarget) this.statusTarget.textContent = "Returned to previous view."
      } else {
        this.fit()
        if (this.hasStatusTarget) this.statusTarget.textContent = "Returned to fitted view."
      }
      return
    }
    const targetId = this.selectedId || this.focusId
    const node = this.cy.getElementById(targetId)
    if (!node.nonempty()) return
    const cardBox = node.boundingBox({ includeLabels: true, includeOverlays: false })
    const cardWidth = Math.max(node.outerWidth(), cardBox.w)
    const scale = this.constructor.focusScale(this.cy.width(), cardWidth)
    this.previousViewport = { zoom: this.cy.zoom(), pan: { ...this.cy.pan() } }
    this.cy.minZoom(Math.min(this.floor(), scale))
    this.cy.zoom({ level: scale, position: node.position() })
    this.cy.center(node)
    this.focusZoomTargetId = targetId
    this.syncFocusZoom(true)
    this.announce(targetId, `focused at ${scale.toFixed(2)}×`)
  }

  syncFocusZoom(active) {
    this.focusZoomActive = Boolean(active)
    if (this.hasFocusZoomTarget) {
      this.focusZoomTarget.setAttribute("aria-pressed", String(this.focusZoomActive))
    }
  }

  // The fitted view with this unit in the middle of the canvas. The zoom
  // takes the extent symmetrically around the focus, but gives up at most
  // a quarter of the plain fit for it; the focus then moves toward the
  // middle as far as keeps every unit in view. A neighbourhood with units
  // on one side only has no middle to keep, and takes the plain fit. No
  // zoom goes below READABLE_ZOOM: a neighbourhood too large for the canvas
  // at that zoom keeps this unit in the middle and is reached by panning.
  static view(box, points, focus, width, height, floor = this.READABLE_ZOOM) {
    const pad = 21
    const room = [Math.max(1, width - 2 * pad), Math.max(1, height - 2 * pad)]
    const clamp = (zoom) => Math.min(this.MAX_ZOOM, Math.max(floor, zoom))
    const plain = clamp(Math.min(room[0] / Math.max(1, box.x2 - box.x1), room[1] / Math.max(1, box.y2 - box.y1)))
    const half = [Math.max(focus.x - box.x1, box.x2 - focus.x, 1), Math.max(focus.y - box.y1, box.y2 - focus.y, 1)]
    const centred = clamp(Math.min(room[0] / (2 * half[0]), room[1] / (2 * half[1])))
    const sides = points.some((p) => p.x < focus.x) && points.some((p) => p.x > focus.x)
    const zoom = sides ? Math.max(centred, 0.75 * plain) : plain
    const pan = (size, at, low, high) => {
      const ideal = size / 2 - zoom * at
      const lowest = pad - zoom * low
      const highest = size - pad - zoom * high
      // When the extent fits, [lowest, highest] keeps both sides inside padding.
      // When wider than the viewport (lowest > highest), clamping to [highest, lowest]
      // avoids leaving dead empty space on one side while clipping the opposite column.
      return Math.min(Math.max(lowest, highest), Math.max(Math.min(lowest, highest), ideal))
    }
    return { zoom, pan: { x: this.oneSide(pan(width, focus.x, box.x1, box.x2), zoom, focus.x, box, width, pad), y: pan(height, focus.y, box.y1, box.y2) } }
  }

  // A neighbourhood wider than the canvas at the readable zoom cannot fit, and a centred view crops both
  // sides. Show one whole side instead, the one nearer the centred view, while this unit stays in the
  // middle half of the canvas; when neither side can, keep this unit centred.
  static oneSide(x, zoom, focusX, box, width, pad) {
    const lowest = pad - zoom * box.x1
    const highest = width - pad - zoom * box.x2
    if (lowest <= highest) return x
    const middle = (p) => p + zoom * focusX >= width / 4 && p + zoom * focusX <= (3 * width) / 4
    const sides = [lowest, highest].filter(middle).sort((p, q) => Math.abs(p - x) - Math.abs(q - x))
    return sides.length ? sides[0] : x
  }

  // The extent of the units about to be drawn, from their positions and sizes.
  static extent(elements) {
    const box = { x1: Infinity, y1: Infinity, x2: -Infinity, y2: -Infinity }
    for (const { group, data, position } of elements) {
      if (group !== "nodes" || !position) continue
      box.x1 = Math.min(box.x1, position.x - data.w / 2)
      box.x2 = Math.max(box.x2, position.x + data.w / 2)
      box.y1 = Math.min(box.y1, position.y - data.h / 2)
      box.y2 = Math.max(box.y2, position.y + data.h / 2)
    }
    return Number.isFinite(box.x1) ? box : { x1: 0, y1: 0, x2: 1, y2: 1 }
  }

  // The lowest zoom. Graph of pinned (fitAll) must show every pinned unit, so
  // its floor is the fit zoom; every neighbourhood's is the readable zoom.
  floor() { return this.fitAllValue ? this.constructor.FIT_ZOOM : this.constructor.READABLE_ZOOM }

  zoomIn() { this.zoom(1.25) }
  zoomOut() { this.zoom(0.8) }

  zoom(factor) {
    if (!this.cy) return
    this.previousViewport = null
    this.focusZoomTargetId = null
    this.cy.minZoom(this.floor())
    const extent = this.cy.extent()
    this.cy.zoom({ level: this.cy.zoom() * factor, position: { x: (extent.x1 + extent.x2) / 2, y: (extent.y1 + extent.y2) / 2 } })
    this.syncFocusZoom(false)
  }

  // --- fixed-frame metric lenses ------------------------------------------
  // Switching lenses changes only fill/border encoding and the key: node
  // positions, box sizes, zoom, pan, selection and hit targets never move.
  // Missing metrics remain unknown (dashed neutral), never coerced to zero.
  renderLensBar() {
    if (!this.hasLensBarTarget || !this.hasLensButtonsTarget) return
    const available = this.availableLenses || ["type"]
    if (available.length < 2) {
      this.lensBarTarget.hidden = true
      this.lensButtonsTarget.replaceChildren()
      return
    }
    this.lensBarTarget.hidden = false
    const buttons = available.map((key) => {
      const spec = this.constructor.LENSES[key]
      const button = document.createElement("button")
      button.type = "button"
      button.dataset.lens = key
      button.dataset.action = "graph#pickLens"
      button.setAttribute("aria-pressed", String(key === this.activeLens))
      button.textContent = spec.label
      return button
    })
    this.lensButtonsTarget.replaceChildren(...buttons)
  }

  pickLens(event) {
    const lens = event.currentTarget?.dataset?.lens
    if (lens) this.setLens(lens)
  }

  setLens(lens, { announce = true } = {}) {
    if (!this.cy || !this.availableLenses?.includes(lens)) return
    this.activeLens = lens
    this.element.dataset.graphLens = lens
    this.cy.batch(() => this.applyLensColors(lens))
    this.syncLensUI()
    if (this.payload?.truncation?.truncated) this.facts()
    if (!announce) return
    const spec = this.constructor.LENSES[lens]
    if (this.selectedEdgeId) {
      this.announceEdge(this.selectedEdgeId, `${spec.label} lens active`)
    } else {
      this.announce(this.selectedId || this.focusId, `${spec.label} lens active`)
    }
  }

  applyLensColors(lens) {
    if (!this.cy) return
    const spec = this.constructor.LENSES[lens] || this.constructor.LENSES.type
    if (!spec.field) {
      this.cy.nodes().forEach((node) => {
        node.removeClass("metric-lens metric-unknown")
        const tone = this.typePalette?.get(this.byId?.get(node.id())?.type)
        if (tone) node.data({ fill: tone.fill, border: tone.border })
      })
      return
    }
    const values = []
    for (const d of this.byId.values()) {
      const v = d?.[spec.field]
      if (typeof v === "number" && Number.isFinite(v)) values.push(v)
    }
    const min = values.length ? Math.min(...values) : 0
    const max = values.length ? Math.max(...values) : 0
    const t = this.tokens()
    const panel = this.rgb(t.panel)
    const link = this.rgb(t.link)
    const mod = this.rgb(t.mod)
    const hot = this.rgb(t.hot)
    const stepColor = (ratio) => {
      if (!panel) return { fill: t.panel, border: t.rule2 }
      if (ratio < 0.25) return { fill: link ? this.mix(link, panel, 0.12) : t.panel, border: link ? this.mix(link, panel, 0.45) : t.rule2 }
      if (ratio < 0.55) return { fill: mod ? this.mix(mod, panel, 0.20) : t.panel, border: mod ? this.mix(mod, panel, 0.60) : t.rule2 }
      if (ratio < 0.85) return { fill: hot ? this.mix(hot, panel, 0.28) : t.panel, border: hot ? this.mix(hot, panel, 0.74) : t.rule2 }
      return { fill: hot ? this.mix(hot, panel, 0.40) : t.panel, border: hot ? this.mix(hot, panel, 0.92) : t.hot }
    }
    const normalize = (v) => {
      if (max <= min) return max === 0 ? 0 : 0.5
      if (spec.scale === "log") return Math.log1p(v - min) / Math.log1p(max - min)
      return Math.sqrt((v - min) / (max - min))
    }
    this.cy.nodes().forEach((node) => {
      node.addClass("metric-lens")
      const d = this.byId?.get(node.id())
      const v = d?.[spec.field]
      if (typeof v !== "number" || !Number.isFinite(v)) {
        node.addClass("metric-unknown")
        node.data({ fill: t.panel, border: t.dim })
        return
      }
      node.removeClass("metric-unknown")
      node.data(stepColor(normalize(v)))
    })
  }

  syncLensUI() {
    const spec = this.constructor.LENSES[this.activeLens || "type"] || this.constructor.LENSES.type
    if (this.hasLensButtonsTarget) {
      this.lensButtonsTarget.querySelectorAll("button[data-lens]").forEach((button) => {
        button.setAttribute("aria-pressed", String(button.dataset.lens === spec.key))
      })
    }
    if (this.hasLensKeyTarget) {
      this.lensKeyTarget.hidden = spec.key === "type"
      this.lensKeyTarget.dataset.activeLens = spec.key
      this.lensKeyTarget.querySelectorAll("[data-lens-key]").forEach((el) => {
        el.setAttribute("aria-hidden", String(spec.key === "type" || el.dataset.lensKey !== spec.key))
      })
    }
    const noteEl = this.hasLegendNoteTarget ? this.legendNoteTarget : this.panelTarget?.querySelector(".legend .lg-note")
    if (noteEl) noteEl.textContent = spec.note
  }

  metricSummary(d) {
    const spec = this.constructor.LENSES[this.activeLens || "type"]
    if (!spec?.field) return null
    const v = d?.[spec.field]
    if (typeof v !== "number" || !Number.isFinite(v)) return `${spec.label.toLowerCase()}: ${spec.missing}`
    if (spec.key === "pagerank") return `weight ${v.toFixed(3)}`
    if (spec.key === "churn") {
      if (v === 0) return "churn: 0 commits in published window (does not establish history availability or inactivity)"
      return `churn: ${v} ${v === 1 ? "commit" : "commits"} in published window`
    }
    return `${spec.label.toLowerCase()}: ${v} ${spec.unit}`.trim()
  }

  // --- owned reachable edge / bridge picking ------------------------------
  // Parallel edges and overlapping taxi trunks never depend on draw order:
  // tapping an ambiguous hit region (or pressing `e` on a unit) opens an
  // accessible picker where every edge owns its own clickable button.
  handleEdgeTap(event) {
    const tapped = event.target
    if (!tapped?.nonempty?.()) return
    const candidates = this.edgesNearTap(tapped, event.renderedPosition)
    if (!candidates.length) return
    if (candidates.length === 1) {
      this.selectEdge(candidates[0].id)
      this.renderEdgePicker(candidates, { heading: "Selected edge", focus: false })
      return
    }
    this.renderEdgePicker(candidates, { heading: `${candidates.length} edges here — pick one`, focus: true })
    if (this.hasStatusTarget) {
      this.statusTarget.textContent = `${candidates.length} parallel or overlapping edges at this target. Choose one from the edge picker below.`
    }
  }

  edgesNearTap(tapped, renderedPos) {
    const found = new Map()
    const tappedData = this.byEdgeId?.get(tapped.id())
    if (tappedData) {
      const pair = this.edgesByPair?.get(this.constructor.pairKey(tappedData.source, tappedData.target)) || [tappedData]
      for (const edgeData of pair) found.set(edgeData.id, edgeData)
    }
    if (renderedPos && this.cy) {
      const coarse = window.matchMedia?.("(pointer: coarse)")?.matches
      const radius = coarse ? 16 : 10
      this.cy.edges().forEach((edge) => {
        if (found.has(edge.id())) return
        const pts = this.edgePolyline(edge)
        for (let i = 1; i < pts.length; i += 1) {
          const dist = this.constructor.pointToSegmentDistance(renderedPos.x, renderedPos.y, pts[i - 1].x, pts[i - 1].y, pts[i].x, pts[i].y)
          if (dist <= radius) {
            const data = this.byEdgeId?.get(edge.id())
            if (data) found.set(data.id, data)
            break
          }
        }
      })
    }
    return [...found.values()].sort((a, b) => this.compareEdgeData(a, b))
  }

  edgePolyline(edge) {
    const finite = (pt) => pt && Number.isFinite(pt.x) && Number.isFinite(pt.y)
    let src = null
    let tgt = null
    try { src = edge.renderedSourceEndpoint?.() } catch (_error) { /* omit before layout */ }
    try { tgt = edge.renderedTargetEndpoint?.() } catch (_error) { /* omit before layout */ }
    if (!finite(src) || !finite(tgt)) return []
    const isLoop = Boolean(edge.isLoop?.())
    let controls = null
    try {
      const raw = edge.renderedControlPoints?.()
      if (Array.isArray(raw)) {
        const valid = raw.filter(finite)
        if (valid.length) controls = valid
      }
    } catch (_error) { /* not a bezier or loop edge */ }
    if (controls) return this.constructor.sampleQuadraticChain(src, controls, tgt)
    if (isLoop) return []
    const pts = [src]
    try {
      const segs = edge.renderedSegmentPoints?.()
      if (Array.isArray(segs)) {
        for (const pt of segs) if (finite(pt)) pts.push(pt)
      }
    } catch (_error) { /* not a segments or taxi edge */ }
    pts.push(tgt)
    return pts
  }

  endpointLabel(nodeId) {
    const d = this.byId?.get(nodeId)
    if (!d) return String(nodeId || "")
    const name = d.identifier || d.label || nodeId
    const type = d.type_label || d.type
    return type ? `${name} (${type})` : name
  }

  compareEdgeData(a, b) {
    const sa = this.byId?.get(a.source), sb = this.byId?.get(b.source)
    const fa = sa?.identifier || a.source, fb = sb?.identifier || b.source
    if (fa !== fb) return fa < fb ? -1 : 1
    const fta = sa?.type_label || sa?.type || "", ftb = sb?.type_label || sb?.type || ""
    if (fta !== ftb) return fta < ftb ? -1 : 1
    const va = a.via_label || a.via || ""
    const vb = b.via_label || b.via || ""
    if (va !== vb) return va < vb ? -1 : 1
    const ta = this.byId?.get(a.target), tb = this.byId?.get(b.target)
    const tna = ta?.identifier || a.target, tnb = tb?.identifier || b.target
    if (tna !== tnb) return tna < tnb ? -1 : 1
    const tta = ta?.type_label || ta?.type || "", ttb = tb?.type_label || tb?.type || ""
    if (tta !== ttb) return tta < ttb ? -1 : 1
    return a.id < b.id ? -1 : (a.id > b.id ? 1 : 0)
  }

  openNodeEdges(nodeId) {
    if (!this.cy || !nodeId) return
    const node = this.cy.getElementById(nodeId)
    if (!node.nonempty()) return
    const candidates = node.connectedEdges().map((edge) => this.byEdgeId?.get(edge.id())).filter(Boolean).sort((a, b) => this.compareEdgeData(a, b))
    if (!candidates.length) {
      this.announce(nodeId, "no drawn edges connected to this unit")
      return
    }
    const name = this.endpointLabel(nodeId)
    this.renderEdgePicker(candidates, { heading: `${candidates.length} ${candidates.length === 1 ? "edge" : "edges"} on ${name}`, focus: true })
  }

  renderEdgePicker(candidates, { heading = "Edges", focus = false } = {}) {
    if (!this.hasEdgePickerTarget || !this.hasEdgePickerListTarget) return
    this.edgePickerTarget.hidden = false
    if (this.hasEdgePickerTitleTarget) this.edgePickerTitleTarget.textContent = heading
    const prefix = this.element?.id ? `${this.element.id}-` : ""
    const baseLabels = candidates.map((edgeData) => {
      const from = this.endpointLabel(edgeData.source)
      const to = this.endpointLabel(edgeData.target)
      const via = edgeData.via_label || edgeData.via
      const extras = [edgeData.through ? `via ${edgeData.through}` : null, edgeData.cross_database ? "cross-database" : null].filter(Boolean)
      return extras.length ? `${from} → ${via} → ${to} (${extras.join(", ")})` : `${from} → ${via} → ${to}`
    })
    const totals = new Map()
    for (const label of baseLabels) totals.set(label, (totals.get(label) || 0) + 1)
    const seen = new Map()
    const buttons = candidates.map((edgeData, idx) => {
      const base = baseLabels[idx]
      const count = totals.get(base) || 1
      const index = (seen.get(base) || 0) + 1
      seen.set(base, index)
      const button = document.createElement("button")
      button.type = "button"
      button.id = `${prefix}edge-pick-${String(edgeData.id).replace(/[^A-Za-z0-9_-]/g, "_")}`
      button.className = "edge-pick-item"
      button.dataset.edgeId = edgeData.id
      button.dataset.action = "graph#pickEdge"
      button.setAttribute("aria-pressed", String(edgeData.id === this.selectedEdgeId))
      button.textContent = count > 1 ? `${base} (#${index} of ${count})` : base
      return button
    })
    this.edgePickerListTarget.replaceChildren(...buttons)
    if (focus && buttons[0]) buttons[0].focus()
  }

  pickEdge(event) {
    const edgeId = event.currentTarget?.dataset?.edgeId
    if (edgeId) this.selectEdge(edgeId)
  }

  selectEdge(edgeId) {
    if (!this.cy || !edgeId) return
    const edge = this.cy.getElementById(edgeId)
    if (!edge.nonempty()) return
    this.selectedEdgeId = edgeId
    const lit = this.cy.edges(".lit")
    lit.removeClass("lit")
    if (this.lightEdges) lit.removeClass("detail")
    edge.addClass("lit")
    if (this.lightEdges) {
      edge.data("off", this.edgeOffset(edge.data("label")))
      edge.addClass("detail")
    }
    if (this.hasEdgePickerListTarget) {
      this.edgePickerListTarget.querySelectorAll("button[data-edge-id]").forEach((button) => {
        button.setAttribute("aria-pressed", String(button.dataset.edgeId === edgeId))
      })
    }
    if (this.hasListTarget) {
      this.listTarget.querySelectorAll("tr[data-edge].focus").forEach((row) => row.classList.remove("focus"))
      const row = this.listTarget.querySelector(`tr[data-edge="${CSS.escape ? CSS.escape(edgeId) : edgeId}"]`)
      if (row) row.classList.add("focus")
    }
    this.announceEdge(edgeId)
  }

  announceEdge(edgeId, extra = null) {
    if (!this.hasStatusTarget) return
    const edgeData = this.byEdgeId?.get(edgeId)
    if (!edgeData) return
    const from = this.endpointLabel(edgeData.source)
    const to = this.endpointLabel(edgeData.target)
    const via = edgeData.via_label || edgeData.via
    const details = [
      `${from} ${via} ${to}`,
      edgeData.depth ? `${edgeData.depth} ${edgeData.depth === 1 ? "hop" : "hops"}` : null,
      edgeData.through ? `through ${edgeData.through}` : null,
      edgeData.cross_database ? "cross-database" : null,
      extra
    ]
    this.statusTarget.textContent = details.filter(Boolean).join(", ")
  }

  clearEdgeSelection() {
    this.selectedEdgeId = null
    if (this.hasEdgePickerListTarget) {
      this.edgePickerListTarget.querySelectorAll("button[data-edge-id]").forEach((button) => {
        button.setAttribute("aria-pressed", "false")
      })
    }
    if (this.hasListTarget) {
      this.listTarget.querySelectorAll("tr[data-edge].focus").forEach((row) => row.classList.remove("focus"))
    }
  }

  closeEdgePicker({ restoreFocus = true } = {}) {
    const hadFocus = this.hasEdgePickerTarget && this.edgePickerTarget.contains(document.activeElement)
    this.clearEdgeSelection()
    if (this.hasEdgePickerTarget) this.edgePickerTarget.hidden = true
    if (this.hasEdgePickerListTarget) this.edgePickerListTarget.replaceChildren()
    this.restoreLighting()
    if (restoreFocus && hadFocus && this.hasCanvasTarget) this.canvasTarget.focus()
  }

  onEdgePickerKey(event) {
    if (event.key === "Escape") {
      this.closeEdgePicker({ restoreFocus: true })
      event.preventDefault()
      event.stopPropagation()
      return
    }
    if (!this.hasEdgePickerListTarget) return
    const buttons = Array.from(this.edgePickerListTarget.querySelectorAll("button[data-edge-id]"))
    const current = buttons.indexOf(document.activeElement)
    if (current < 0 || buttons.length < 2) return
    let next = -1
    if (event.key === "ArrowDown" || event.key === "ArrowRight") next = (current + 1) % buttons.length
    else if (event.key === "ArrowUp" || event.key === "ArrowLeft") next = (current - 1 + buttons.length) % buttons.length
    else if (event.key === "Home") next = 0
    else if (event.key === "End") next = buttons.length - 1
    if (next < 0) return
    buttons[next].focus()
    event.preventDefault()
    event.stopPropagation()
  }

  restoreLighting() {
    if (!this.cy) return
    if (this.selectedEdgeId) {
      const edge = this.cy.getElementById(this.selectedEdgeId)
      if (edge.nonempty()) {
        const lit = this.cy.edges(".lit")
        lit.removeClass("lit")
        if (this.lightEdges) lit.removeClass("detail")
        edge.addClass("lit")
        if (this.lightEdges) edge.addClass("detail")
        return
      }
    }
    this.light(this.cy.nodes(".sel"))
  }

  // Swap between the interactive Cytoscape canvas and the Mermaid flowchart/source (D-21).
  flowchart() {
    this.show(this.fallbackTarget.hidden)
  }

  show(flowchart) {
    this.fallbackTarget.hidden = !flowchart
    this.panelTarget.classList.toggle("is-mermaid-view", flowchart)
    if (this.hasFlowchartTarget) {
      this.flowchartTarget.setAttribute("aria-pressed", String(flowchart))
      this.flowchartTarget.textContent = flowchart ? "Interactive graph" : "Mermaid view"
      this.flowchartTarget.title = flowchart
        ? "Switch back to the interactive draggable graph"
        : "Switch to the static Mermaid flowchart and source"
    }
  }

  key(event) {
    if (!this.cy || event.metaKey || event.ctrlKey || event.altKey) return
    const directions = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }
    if (directions[event.key]) {
      const next = this.neighbour(this.selectedId, ...directions[event.key])
      if (next) this.select(next)
      else this.announce(this.selectedId, "nothing further that way")
    } else if (event.key === "Enter") {
      this.open(this.selectedId)
    } else if (event.key === "o") {
      this.openCode(this.selectedId)
    } else if (event.key === "e") {
      this.openNodeEdges(this.selectedId)
    } else if (event.key === "f") {
      this.focusZoom()
    } else if (event.key === "Escape") {
      if (this.hasEdgePickerTarget && !this.edgePickerTarget.hidden) this.closeEdgePicker({ restoreFocus: true })
      else return
    } else if (event.key === " " && this.pickValue) {
      this.togglePick(this.selectedId)
    } else if (event.key === "Home") {
      this.select(this.focusId)
    } else if (event.key === "+" || event.key === "=") {
      this.zoomIn()
    } else if (event.key === "-") {
      this.zoomOut()
    } else if (event.key === "0") {
      this.fit()
    } else {
      return
    }
    event.preventDefault()
    event.stopPropagation()
  }

  // The unit an arrow reaches: among the selected unit's neighbours on the
  // canvas, the nearest one in that direction (within 60° of it); failing
  // that, the nearest unit in that direction at all.
  neighbour(id, dx, dy) {
    const from = this.cy.getElementById(id)
    if (!from.nonempty()) return null
    const origin = from.position()
    const score = (node) => {
      const p = node.position()
      const vx = p.x - origin.x
      const vy = p.y - origin.y
      const along = vx * dx + vy * dy
      if (along <= 0) return Infinity
      const across = Math.abs(vx * dy - vy * dx)
      if (across > along * Math.tan(Math.PI / 3)) return Infinity
      return along + across * 2
    }
    const best = (collection) => {
      let pick = null
      let low = Infinity
      collection.forEach((node) => {
        const s = score(node)
        if (s < low || (s === low && pick && node.id() < pick.id())) { low = s; pick = node }
      })
      return pick
    }
    const pick = best(from.neighborhood().nodes()) || best(this.cy.nodes().not(from))
    return pick ? pick.id() : null
  }

  select(id, { announce = true } = {}) {
    if (!this.cy || !id) return
    this.cy.nodes(".sel").removeClass("sel")
    const node = this.cy.getElementById(id)
    if (!node.nonempty()) return
    this.selectedId = id
    this.syncOpenCode(id)
    if (!announce) return
    this.clearEdgeSelection()
    node.addClass("sel")
    this.light(node)
    const extent = this.cy.extent()
    const p = node.position()
    if (p.x < extent.x1 || p.x > extent.x2 || p.y < extent.y1 || p.y > extent.y2) this.cy.center(node)
    this.announce(id)
  }

  light(node) {
    if (!this.cy) return
    const lit = this.cy.edges(".lit")
    lit.removeClass("lit")
    if (this.lightEdges) lit.removeClass("detail")
    if (!node?.nonempty?.()) return
    const next = node.connectedEdges()
    next.addClass("lit")
    if (this.lightEdges) {
      next.forEach((edge) => edge.data("off", this.edgeOffset(edge.data("label"))))
      next.addClass("detail")
    }
  }

  announce(id, extra = null) {
    const d = this.byId?.get(id)
    if (!d || !this.hasStatusTarget) return
    const node = this.cy.getElementById(id)
    const outgoing = node.outgoers("edge").length
    const incoming = node.incomers("edge").length
    const marks = [d.hub ? "hub" : null, d.cycle ? "in a cycle" : null, d.bridge_score != null ? `bridge (score ${d.bridge_score})` : null].filter(Boolean)
    const parts = [
      `${d.identifier}, ${d.type}${d.focus ? ", this unit" : ""}`,
      marks.length ? `${marks.join(", ")} (graph_analysis, per identifier)` : null,
      this.metricSummary(d),
      this.emphasisNote(this.cy.getElementById(id)),
      `${outgoing} ${outgoing === 1 ? "dependency" : "dependencies"} and ${incoming} ${incoming === 1 ? "dependent" : "dependents"} drawn`,
      extra,
      d.focus ? "arrows move along edges" : "Enter opens its graph"
    ]
    this.statusTarget.textContent = parts.filter(Boolean).join("; ")
  }

  emphasisNote(node) {
    const range = this.hasEmphasisValue && this.emphasisValue === "range"
    if (node.hasClass("chg")) return "changed in this range"
    if (node.hasClass("br1")) return range ? "affected directly" : "a change here reaches it directly"
    if (node.hasClass("br2")) return range ? "affected transitively" : "a change here reaches it transitively"
    return null
  }

  // Add a unit to the guide's context, or take it out, and tell the panel.
  togglePick(id) {
    const d = this.byId?.get(id)
    if (!this.cy || !d || !d.identifier) return
    const node = this.cy.getElementById(id)
    const added = !this.picked.has(id)
    if (added) {
      if (this.picked.size >= 20) { this.announce(id, "the guide takes at most 20 units"); return }
      this.picked.set(id, { identifier: d.identifier, type: d.type })
    } else {
      this.picked.delete(id)
    }
    node.toggleClass("pick", added)
    this.firePick()
    const count = this.picked.size
    this.announce(id, `${added ? "added to" : "taken from"} the guide's context, ${count} ${count === 1 ? "unit" : "units"} selected`)
  }

  clearPicks() {
    if (this.picked.size === 0) return
    this.cy?.nodes(".pick").removeClass("pick")
    this.picked.clear()
    this.firePick()
    if (this.hasStatusTarget) this.statusTarget.textContent = "Graph selection cleared from the guide's context."
  }

  firePick() {
    document.dispatchEvent(new CustomEvent("woods-map:graph-pick", { detail: { units: [...this.picked.values()] } }))
  }

  open(id) {
    const d = this.byId?.get(id)
    if (!d || d.focus) return
    window.location.assign(this.unitUrl(d))
  }

  openCode(id) {
    const d = this.byId?.get(id)
    if (!d || !this.hasCodeUrlValue || !this.codeUrlValue) return
    window.location.assign(this.resolveUrl(this.codeUrlValue, d))
  }

  syncOpenCode(id) {
    if (!this.hasOpenCodeTarget || !this.hasCodeUrlValue || !this.codeUrlValue) return
    const d = this.byId?.get(id)
    if (!d || !d.identifier || !d.type) return
    this.openCodeTarget.href = this.resolveUrl(this.codeUrlValue, d)
    this.openCodeTarget.textContent = `Open code: ${d.identifier}`
  }

  // Rails route globbing escapes everything outside RFC 3986's unreserved
  // and sub-delimiter sets, keeping ":", "@" and "/"; this matches it.
  unitUrl(d) {
    return this.resolveUrl(this.unitUrlValue, d)
  }

  resolveUrl(template, d) {
    const escape = (value) => Array.from(new TextEncoder().encode(value), (byte) => {
      const ch = String.fromCharCode(byte)
      return byte < 128 && /[A-Za-z0-9\-._~!$&'()*+,;=:@/]/.test(ch) ? ch : `%${byte.toString(16).toUpperCase().padStart(2, "0")}`
    }).join("")
    // In a query string (the full-screen page re-centres) values are components.
    const query = template.indexOf("?")
    const inQuery = (marker) => query >= 0 && template.indexOf(marker) > query
    const encode = (marker, value) => (inQuery(marker) ? encodeURIComponent(value) : escape(value))
    return template.replace("__type__", encode("__type__", d.type)).replace("__identifier__", encode("__identifier__", d.identifier))
  }

  facts() {
    if (!this.hasFactsTarget) return
    const t = this.payload.truncation || {}
    const nodes = this.payload.elements.nodes.length
    const edges = this.payload.elements.edges.length
    const query = this.payload.query || {}
    const facts = [
      query.summary || `${query.centre}, depth ${query.depth}, ${this.constructor.DIRECTION_WORDS[query.direction] || query.direction}`,
      `${nodes} ${nodes === 1 ? "unit" : "units"}`,
      `${edges} ${edges === 1 ? "edge" : "edges"}`
    ]
    if (this.blastDrawn != null) {
      const total = this.blastValue.length
      if (this.hasEmphasisValue && this.emphasisValue === "range") {
        const changed = this.blastValue.filter((unit) => unit.distance === 0).length
        facts.push(`${changed} changed and ${total - changed} affected in the report, ${this.blastDrawn} drawn`)
      } else {
        facts.push(`a change here reaches ${total} ${total === 1 ? "unit" : "units"}, ${this.blastDrawn} drawn`)
      }
    }
    if (this.flowSteps?.length) facts.push(`flow ${this.flowValue.entry_point}, ${this.flowSteps.length} of ${this.flowValue.total || this.flowSteps.length} steps drawn`)
    if (t.truncated) {
      const boundaryHint = this.activeLens && this.activeLens !== "type" ? "+hidden units have more" : "dashed units have more"
      facts.push(`${t.omitted_nodes} more units and ${t.omitted_edges} edges hidden past the ${t.node_limit}-unit limit; ${boundaryHint}`)
    }
    const generation = this.payload.provenance?.generation
    if (this.hasGenerationValue && generation != null && generation !== this.generationValue) {
      facts.push(`drawn from gen ${generation}, newer than this page's gen ${this.generationValue}: reload`)
    }
    this.factsTarget.replaceChildren(...facts.map((text) => {
      const span = document.createElement("span")
      span.textContent = text
      return span
    }))
  }

  // List equivalent: ↑ / ↓ move between the rows' first links; a row in focus
  // lights its edge on the canvas.
  onListKey(event) {
    if (event.key !== "ArrowUp" && event.key !== "ArrowDown") return
    const row = event.target.closest("tbody tr")
    if (!row) return
    const rows = Array.from(this.listTarget.querySelectorAll("tbody tr")).filter((tr) => tr.querySelector("a"))
    const next = rows[rows.indexOf(row) + (event.key === "ArrowDown" ? 1 : -1)]
    if (!next) return
    next.querySelector("a").focus()
    event.preventDefault()
  }

  onListFocus(event) {
    if (!this.cy) return
    const id = event.target.closest("tr")?.dataset.edge
    if (!id) return
    this.cy.edges(".lit").removeClass("lit")
    this.cy.getElementById(id).addClass("lit")
  }

  fail(error) {
    this.cy?.destroy()
    this.cy = null
    this.panelTarget.hidden = true
    if (this.hasPositionsTarget) this.positionsTarget.hidden = true
    this.fallbackTarget.hidden = false
    this.element.dataset.graphError = "error"
    if (this.hasMessageTarget) {
      const reason = error?.message ? `: ${String(error.message).replace(/\.\s*$/, "")}` : ""
      this.messageTarget.textContent = `The interactive graph could not be drawn${reason}. The flowchart and the list show the same edges.`
      this.messageTarget.hidden = false
    }
    console.warn("woods-map: graph left to the flowchart and the list", error)
  }

  // --- tokens -------------------------------------------------------------

  tokens() {
    const style = getComputedStyle(this.canvasTarget)
    const read = (name) => style.getPropertyValue(`--${name}`).trim()
    return Object.fromEntries(["bg", "panel", "text", "bright", "mut", "dim", "rule2", "select", "hot", "mod", "link"].map((name) => [name, read(name)]))
  }

  font() {
    const style = getComputedStyle(this.canvasTarget)
    const size = parseFloat(style.getPropertyValue("--dia-fs")) || 12
    const family = style.getPropertyValue("--ff-data").trim() || "monospace"
    return { size, family, css: `${size}px ${family}` }
  }

  measure(text, font) {
    if (!this.ruler) this.ruler = document.createElement("canvas").getContext("2d")
    this.ruler.font = font.css
    return this.ruler.measureText(text).width
  }

  // Each type's tint and border: the --g its [data-gtype] rule sets in map.css,
  // mixed into the panel colour as the legend's swatches mix it.
  palette(nodes) {
    const computed = getComputedStyle(this.canvasTarget)
    const fallbackFill = computed.getPropertyValue("--panel").trim()
    const fallbackBorder = computed.getPropertyValue("--rule2").trim()
    const panel = this.rgb(fallbackFill)
    const probe = document.createElement("i")
    probe.hidden = true
    this.canvasTarget.appendChild(probe)
    const tints = new Map()
    for (const type of new Set(nodes.map((node) => node.data.type))) {
      probe.dataset.gtype = type || ""
      const hue = this.rgb(getComputedStyle(probe).getPropertyValue("--g"))
      tints.set(type, {
        fill: hue && panel ? this.mix(hue, panel, this.constructor.TINT) : fallbackFill,
        border: hue && panel ? this.mix(hue, panel, this.constructor.BORDER_TINT) : fallbackBorder
      })
    }
    probe.remove()
    return tints
  }

  rgb(value) {
    const text = String(value || "").trim()
    let match = text.match(/^#([0-9a-f]{6})$/i)
    if (match) return [0, 2, 4].map((i) => parseInt(match[1].slice(i, i + 2), 16))
    match = text.match(/^#([0-9a-f]{3})$/i)
    if (match) return [...match[1]].map((c) => parseInt(c + c, 16))
    match = text.match(/^rgba?\(\s*([\d.]+)[\s,]+([\d.]+)[\s,]+([\d.]+)/i)
    return match ? match.slice(1, 4).map(Number) : null
  }

  mix(hue, base, amount) {
    const channel = (i) => Math.round(hue[i] * amount + base[i] * (1 - amount))
    return `rgb(${channel(0)}, ${channel(1)}, ${channel(2)})`
  }
}
