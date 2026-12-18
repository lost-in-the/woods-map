// Real browser regression for the Graph tab's canvas (M5): the shipped graph controller
// draws a generated schema-version-1 neighbourhood at the endpoint's limits (300 units,
// 1,000 edges) with the vendored Cytoscape and times it, and the canvas is
// keyboard-operable: arrows move along edges, Enter opens, Home returns.
//
// Only the first draw is timed. It runs before any timer in the page has fired: once one
// has, Chromium's virtual time (--virtual-time-budget) stops performance.now() counting
// synchronous work, so later timings in this page would read zero.
document.body.className = "wm page"
document.body.dataset.theme = "dark"

// A depth-2 neighbourhood shaped like the endpoint's output: the focus, 45 units one hop
// out on either side, the rest two hops out, and extra edges that each touch a unit one
// hop out (every edge of a two-hop traversal does).
function neighbourhood(units, edgeCount) {
  let seed = 7
  const random = () => (seed = (seed * 16807) % 2147483647) / 2147483647
  const types = ["model", "controller", "view_template", "job", "concern", "route", "service"]
  const vias = ["belongs_to", "has_many", "code_reference", "render", "include", "job_enqueue", "route_dispatch"]
  const nodes = []
  for (let i = 0; i < units; i++) {
    nodes.push({ data: {
      id: `n_${i}`, identifier: i === 0 ? "Post" : `Generated::Unit${i}`, label: i === 0 ? "Post" : `Generated::Unit${i}`,
      type: i === 0 ? "model" : types[i % types.length], focus: i === 0, file_path: `app/generated/unit_${i}.rb`,
      pagerank: random() / 50, change_frequency: null, hub: i % 37 === 0, cycle: i % 53 === 0, package: null
    } })
  }
  const edges = []
  const near = Math.min(45, Math.floor(units / 3))
  const edge = (source, target, depth) => {
    edges.push({ data: { id: `e_${edges.length}`, source: `n_${source}`, target: `n_${target}`,
      via: vias[edges.length % vias.length], depth, through: null, cross_database: null } })
  }
  for (let i = 1; i < units; i++) {
    const parent = i <= near ? 0 : 1 + Math.floor(random() * near)
    if (random() < 0.5) edge(parent, i, i <= near ? 1 : 2)
    else edge(i, parent, i <= near ? 1 : 2)
  }
  while (edges.length < edgeCount) {
    const a = 1 + Math.floor(random() * near)
    const b = Math.floor(random() * units)
    if (a === b) continue
    if (random() < 0.5) edge(a, b, 2)
    else edge(b, a, 2)
  }
  return {
    schema_version: 1,
    query: { centre: "Post", type: "model", depth: 2, direction: "both", types: null, via: null, package: null, node_limit: 300, edge_limit: 1000 },
    provenance: { generation: 3, analysis_scope: "identifier" },
    elements: { nodes, edges },
    truncation: { truncated: true, node_limit: 300, edge_limit: 1000, total_nodes: 340, total_edges: 1100, omitted_nodes: 40, omitted_edges: 100,
      boundaries: [{ node_id: "n_3", hidden_edges: 9, hidden_nodes: 7 }] }
  }
}

function mount(id, extra = {}) {
  const body = document.createElement("div")
  body.id = id
  body.innerHTML = `
<div data-graph-target="positions" hidden><button type="button">reset positions</button></div>
<div class="dia graph" hidden><div class="dh"><b>Neighbourhood</b><span class="gfacts"></span><span class="tools"><button class="tool" type="button" aria-pressed="false">flowchart</button></span></div>
<div class="graph-lens-bar" hidden><span class="graph-lens-label">Lens</span><span class="seg graph-lens-seg"></span><span class="graph-lens-key" hidden><span class="glens-scale" aria-hidden="true"><i class="sw glens" data-step="0"></i><i class="sw glens" data-step="1"></i><i class="sw glens" data-step="2"></i><i class="sw glens" data-step="3"></i></span><span class="glens-text"><span data-lens-key="pagerank">Weight: low to high</span><span data-lens-key="churn" aria-hidden="true">Published-window commits: low to high</span><span data-lens-key="loc" aria-hidden="true">Source-file nonblank LOC: low to high</span></span><span class="glens-sep" aria-hidden="true">·</span><i class="sw glens-unknown" aria-hidden="true"></i><span class="glens-text"><span data-lens-key="pagerank">Not indexed</span><span data-lens-key="churn" aria-hidden="true">Not recorded</span><span data-lens-key="loc" aria-hidden="true">Not indexed</span></span></span></div>
<div class="gcanvas-stage"><div class="gcanvas" tabindex="0" role="application" aria-label="Neighbourhood"></div><button class="hud-focus" type="button" aria-pressed="false">Focus</button></div>
<div class="graph-edge-picker" role="region" aria-label="Edge picker" hidden><div class="edge-picker-head"><b class="ep-title"></b><button class="tool" type="button">Close</button></div><div class="ep-list"></div></div>
<p class="gstatus" role="status"></p><div class="legend"><div class="lg-meta"><span class="lg-note"></span></div></div></div>
<p class="cap refusal" role="status" hidden></p>
<div class="fallback"><pre>flowchart LR</pre></div>
<section class="list"><table><tbody><tr data-edge="e_0"><td><a href="#a">a</a></td></tr><tr data-edge="e_1"><td><a href="#b">b</a></td></tr></tbody></table></section>`
  document.body.appendChild(body)
  const controller = new GraphController()
  const q = (selector) => body.querySelector(selector)
  Object.assign(controller, {
    element: body, urlValue: "", hasUrlValue: true, unitUrlValue: "/woods/units/__type__/__identifier__/graph?depth=2",
    generationValue: 3, hasGenerationValue: true, cacheValue: `3|model|Post|${id}`, hasCacheValue: true, blastValue: [], hasBlastValue: true,
    panelTarget: q(".dia.graph"), canvasTarget: q(".gcanvas"), hasCanvasTarget: true, factsTarget: q(".gfacts"), hasFactsTarget: true,
    statusTarget: q(".gstatus"), hasStatusTarget: true, messageTarget: q(".refusal"), hasMessageTarget: true,
    fallbackTarget: q(".fallback"), flowchartTarget: q(".tool"), hasFlowchartTarget: true,
    positionsTarget: q("[data-graph-target=positions]"), hasPositionsTarget: true,
    listTarget: q(".list"), hasListTarget: true, pickValue: false, hasPickValue: true,
    lensBarTarget: q(".graph-lens-bar"), hasLensBarTarget: true,
    lensButtonsTarget: q(".graph-lens-seg"), hasLensButtonsTarget: true,
    lensKeyTarget: q(".graph-lens-key"), hasLensKeyTarget: true,
    legendNoteTarget: q(".lg-note"), hasLegendNoteTarget: true,
    edgePickerTarget: q(".graph-edge-picker"), hasEdgePickerTarget: true,
    edgePickerTitleTarget: q(".ep-title"), hasEdgePickerTitleTarget: true,
    edgePickerListTarget: q(".ep-list"), hasEdgePickerListTarget: true,
    focusZoomTarget: q(".hud-focus"), hasFocusZoomTarget: true
  }, extra)
  controller.edgePickerTarget.addEventListener("keydown", (event) => controller.onEdgePickerKey(event))
  controller.connect()
  return controller
}

function press(element, key) {
  const event = new KeyboardEvent("keydown", { key, bubbles: true, cancelable: true })
  element.dispatchEvent(event)
  return event.defaultPrevented
}

// The drawing, timed: everything here is synchronous in the module's top level, so it all
// happens before the load event, when --dump-dom reads the page, and no virtual time is
// involved. The frame is rendered synchronously through Cytoscape's renderer instead of
// waiting for the next animation frame; it is the same drawing work.
function drawing(cytoscape) {
  // A fixed loop, timed, so a reader can tell a slow machine from a slow draw.
  const calibrationStarted = performance.now()
  let sum = 0
  for (let i = 0; i < 5e7; i++) sum += i % 7
  const calibrationMs = performance.now() - calibrationStarted + (sum < 0 ? 1 : 0)

  const data = neighbourhood(300, 1000)
  const big = mount("big")
  // What load() does while the request is in flight; the draw is timed from data in hand.
  const warmStarted = performance.now()
  big.warm(cytoscape)
  const warmMs = performance.now() - warmStarted
  const opened = []
  big.open = (id) => opened.push(big.byId.get(id).identifier)
  const started = performance.now()
  big.draw(cytoscape, data)
  big.cy.renderer().render()
  const wall = performance.now() - started
  // The first view, before the keyboard steps below select (and so pan to) other units.
  const firstCentre = { ...big.cy.getElementById("n_0").renderedPosition() }
  const firstExtent = { ...big.cy.nodes().renderedBoundingBox({ includeLabels: false }) }

  // Keyboard: focus selects this unit; Right moves to a dependency, Home returns, Enter opens.
  big.canvasTarget.focus()
  const focusSelected = big.selectedId
  const handled = press(big.canvasTarget, "ArrowRight")
  const right = big.byId.get(big.selectedId)
  const rightIsDependency = big.cy.getElementById(focusSelected).outgoers("node").some((node) => node.id() === big.selectedId)
  press(big.canvasTarget, "Enter")
  press(big.canvasTarget, "Home")
  const home = big.selectedId
  const status = big.statusTarget.textContent

  // List rows: a row in focus lights its edge.
  big.listTarget.querySelector("a").focus()
  const lit = big.cy.edges(".lit").map((edge) => edge.id())
  press(big.listTarget.querySelector("a"), "ArrowDown")
  const listMoved = document.activeElement === big.listTarget.querySelectorAll("a")[1]

  // The butterfly (D-30): this unit in the middle of the fitted canvas, alone in its row
  // band, every dependent left of it and every dependency right of it.
  const focusNode = big.cy.getElementById("n_0")
  const fp = focusNode.position()
  const crowding = big.cy.nodes().not(focusNode).filter((node) => {
    const p = node.position()
    return Math.abs(p.x - fp.x) < (node.width() + focusNode.width()) / 2 && Math.abs(p.y - fp.y) < (node.height() + focusNode.height()) / 2 + 21
  })
  // The first view: centred, or (a neighbourhood wider than the canvas) in the middle half with one whole
  // side in view.
  const width = big.cy.width()
  const across = Math.abs(firstCentre.x - width / 2) < 1 || (firstCentre.x >= width / 4 &&
    firstCentre.x <= (3 * width) / 4 && (firstExtent.x1 >= 0 || firstExtent.x2 <= width))
  const butterfly = {
    centred: across && Math.abs(firstCentre.y - big.cy.height() / 2) < 1,
    alone: crowding.length === 0,
    // A unit that is both (an edge each way) stands with the dependencies.
    dependentsLeft: focusNode.incomers("node").difference(focusNode.outgoers("node")).every((node) => node.position().x < fp.x),
    dependenciesRight: focusNode.outgoers("node").every((node) => node.position().x > fp.x)
  }

  // Readable zoom (D-30): the first view of any neighbourhood is centred on this unit at a
  // zoom where names render, the minimum zoom is that zoom, and the buttons and + / - keys
  // zoom within it.
  const readability = (controller, width) => {
    const cy = controller.cy
    const focus = cy.getElementById(controller.focusId)
    const fontSize = (node) => Number.parseFloat(node.style("font-size")) * cy.zoom()
    const floor = () => Number.parseFloat(focus.style("min-zoomed-font-size"))
    const first = { zoom: cy.zoom(), minZoom: cy.minZoom(), named: focus.hasClass("detail") && fontSize(focus) >= floor() }
    const rendered = focus.renderedPosition()
    first.focusInView = rendered.x > 0 && rendered.x < cy.width() && rendered.y > 0 && rendered.y < cy.height()
    first.namedInView = cy.nodes().filter((node) => {
      const p = node.renderedPosition()
      return p.x >= 0 && p.x <= cy.width() && p.y >= 0 && p.y <= cy.height()
    }).every((node) => node.hasClass("detail") && fontSize(node) >= floor())
    first.width = cy.width()
    first.edgesDetailed = cy.edges().every((edge) => edge.hasClass("detail"))
    first.overview = controller.overview === true
    first.heavy = cy.nodes().length > 120 || cy.edges().length > 150
    controller.select(controller.focusId)
    first.litEdges = cy.edges(".lit").length
    first.litDetailed = cy.edges(".lit").every((edge) => edge.hasClass("detail"))
    controller.light(cy.collection())
    first.unlitPlain = cy.edges().every((edge) => edge.hasClass("detail") === !first.heavy)
    const canvas = controller.canvasTarget
    for (let i = 0; i < 40; i++) press(canvas, "-")
    first.floor = cy.zoom()
    controller.zoomOut()
    first.floorHeld = cy.zoom() === first.floor
    press(canvas, "+")
    first.keyIn = cy.zoom() > first.floor
    const raised = cy.zoom()
    controller.zoomIn()
    first.buttonIn = cy.zoom() > raised
    const higher = cy.zoom()
    press(canvas, "-")
    first.keyOut = cy.zoom() < higher
    controller.fit()
    first.fitted = cy.zoom()
    first.requested = width
    return first
  }
  const readable = { wide: readability(big, 1440) }
  const small42 = neighbourhood(42, 80)
  const mid = mount("mid")
  mid.draw(cytoscape, small42)
  readable.mid = readability(mid, 1440)
  const narrow = mount("narrow")
  narrow.canvasTarget.style.width = "390px"
  narrow.draw(cytoscape, small42)
  readable.narrow = readability(narrow, 390)
  const narrowBig = mount("narrow-big")
  narrowBig.canvasTarget.style.width = "390px"
  narrowBig.draw(cytoscape, data)
  readable.narrowBig = readability(narrowBig, 390)

  // Layout stability (A-3): a dragged position is kept per generation and query and
  // restored by the next draw of the same query; forgetting it lays out afresh.
  const small = neighbourhood(40, 80)
  const first = mount("kept")
  first.draw(cytoscape, small)
  first.cy.getElementById("n_5").position({ x: 4321, y: -1234 })
  first.remember()
  const again = mount("kept")
  again.draw(cytoscape, small)
  const kept = again.cy.getElementById("n_5").position()
  const restored = again.element.dataset.graphPositions === "restored" && kept.x === 4321 && kept.y === -1234 &&
    window.localStorage.getItem("woods-map:graph-positions:3|model|Post|kept") !== null
  again.forget()
  const forgotten = again.cy.getElementById("n_5").position().x !== 4321

  // Blast radius tint: units the page's BlastRadius reaches get their distance's class.
  const blasted = mount("blasted")
  blasted.blastValue = [{ identifier: "Generated::Unit1", type: "controller", distance: 1 },
    { identifier: "Generated::Unit2", type: "view_template", distance: 2 }, { identifier: "Elsewhere", type: "model", distance: 2 }]
  blasted.draw(cytoscape, small)
  const tinted = { direct: blasted.cy.nodes(".br1").map((n) => n.id()), transitive: blasted.cy.nodes(".br2").map((n) => n.id()),
    facts: blasted.factsTarget.textContent }

  // Edge routes (D-30): edges between the same two units share one label naming every
  // mechanism; a hub's edges turn at one trunk beside its column; a label whose both ends
  // are shared waits until the edge is lit.
  const pairs = neighbourhood(6, 0)
  pairs.elements.edges = []
  const link = (id, source, target, via) => pairs.elements.edges.push({ data: { id, source, target, via, depth: 1, through: null, cross_database: null } })
  link("p1", "n_0", "n_1", "belongs_to")
  link("p2", "n_1", "n_0", "has_many")
  link("p3", "n_0", "n_2", "code_reference")
  link("p4", "n_0", "n_2", "code_reference")
  link("p5", "n_3", "n_0", "render")
  link("p6", "n_4", "n_0", "include")
  link("p7", "n_5", "n_0", "job_enqueue")
  const routed = mount("routed")
  routed.draw(cytoscape, pairs)
  routed.cy.renderer().render()
  const label = (id) => routed.cy.getElementById(id).data("label")
  const turn = (id) => Math.round(routed.cy.getElementById(id).segmentPoints()?.[0]?.x)
  const routes = {
    labels: ["p1", "p2", "p3", "p4"].map(label),
    trunk: [...new Set(["p5", "p6", "p7"].map(turn))].length,
    outside: ["p5", "p6", "p7"].every((id) => turn(id) < routed.cy.getElementById("n_0").position().x - routed.cy.getElementById("n_0").width() / 2),
    endLabels: ["p5", "p6", "p7"].every((id) => routed.cy.getElementById(id).hasClass("ls"))
  }

  // The impact page's range emphasis (E-3, E-8): distance 0 is a unit the report records as changed.
  const ranged = mount("ranged")
  ranged.emphasisValue = "range"
  ranged.hasEmphasisValue = true
  ranged.blastValue = [{ identifier: "Generated::Unit1", type: "controller", distance: 0 },
    { identifier: "Generated::Unit2", type: "view_template", distance: 1 }]
  ranged.draw(cytoscape, small)
  const ranges = { changed: ranged.cy.nodes(".chg").map((n) => n.id()), direct: ranged.cy.nodes(".br1").map((n) => n.id()),
    facts: ranged.factsTarget.textContent }

  // A self edge on the heaviest, so tallest, unit (a controller that redirects to itself):
  // Cytoscape refused the loop while its step was a fixed 72px.
  const selfish = neighbourhood(6, 6)
  Object.assign(selfish.elements.nodes[0].data, { pagerank: 1, identifier: "PasswordResetsController", label: "PasswordResetsController", type: "controller" })
  selfish.elements.edges.push({ data: { id: "e_self", source: "n_0", target: "n_0", via: "redirect_to", depth: 1, through: null, cross_database: null } })
  const looped = mount("looped")
  looped.draw(cytoscape, selfish)
  looped.cy.renderer().render()
  const loop = { height: looped.cy.getElementById("n_0").height(), wide: looped.cy.getElementById("n_0").width() > 150, refused: looped.cy.getElementById("e_self")._private.rscratch.badLine === true }
// Flow overlay (A-4): the drawn steps and the edge between them are outlined; a step the
// neighbourhood does not draw is left to the page's list; play lights the first step at once.
const flowed = mount("flowed")
const ident = (id) => { const d = small.elements.nodes.find((n) => n.data.id === id).data; return [d.identifier, d.type] }
const e0 = small.elements.edges[0].data
const [from, to] = [ident(e0.source), ident(e0.target)]
flowed.flowValue = { entry_point: "PostsController#create", total: 3, steps: [
  { position: 1, identifier: from[0], type: from[1], from: null, to: null },
  { position: 2, identifier: to[0], type: to[1], from, to },
  { position: 3, identifier: "Elsewhere", type: "model", from: null, to: null }] }
flowed.hasFlowValue = true
flowed.draw(cytoscape, small)
flowed.playFlow()
const flow = { nodes: flowed.cy.nodes(".flow").map((n) => n.id()).sort(), edges: flowed.cy.edges(".flow").map((e) => e.id()),
  expected: [e0.source, e0.target].sort(), edge: e0.id, source: e0.source, current: flowed.cy.nodes(".flowcur").map((n) => n.id()),
  status: flowed.statusTarget.textContent, facts: flowed.factsTarget.textContent }
flowed.stopFlow()
flow.stopped = flowed.cy.elements(".flowcur").length === 0

// Timeline (A-6): a window of commits fills the units they touched; a single commit narrows it; clear empties it.
const timed = mount("timed")
const scrub = document.createElement("div")
scrub.hidden = true
scrub.innerHTML = '<input type="range" min="0" max="1" value="0"><input type="range" min="0" max="1" value="1"><output></output>'
timed.element.appendChild(scrub)
Object.assign(timed, { scrubTarget: scrub, hasScrubTarget: true, scrubFromTarget: scrub.children[0], scrubToTarget: scrub.children[1],
  windowTarget: scrub.children[2], hasTimelineValue: true, timelineValue: [
    { sha: "aaaaaaa", date: "2026-09-01", message: "one", units: [{ identifier: "Generated::Unit1", type: "controller" }] },
    { sha: "bbbbbbb", date: "2026-10-01", message: "two", units: [{ identifier: "Post", type: "model" }, { identifier: "Elsewhere", type: "model" }] }] })
timed.draw(cytoscape, small)
const timeline = { shown: !scrub.hidden }
timed.scrub()
timeline.window = timed.cy.nodes(".tl").map((n) => n.id()).sort()
timeline.windowText = timed.windowTarget.textContent
timed.pickCommit({ currentTarget: { dataset: { commit: "1" } } })
timeline.one = timed.cy.nodes(".tl").map((n) => n.id())
timeline.oneText = timed.windowTarget.textContent
timed.clearWindow()
timeline.cleared = timed.cy.nodes(".tl").length

  // Guide context (M7): Space and Shift+click add a unit to the set the guide panel sends;
  // a clear event empties it; without the guide neither key picks.
  const picks = []
  const onPick = (event) => picks.push(event.detail.units.map((unit) => `${unit.type}:${unit.identifier}`))
  document.addEventListener("woods-map:graph-pick", onPick)
  const picking = mount("picking", { pickValue: true })
  picking.draw(cytoscape, small)
  picking.open = () => { picking.openedOnTap = true }
  picking.canvasTarget.focus()
  press(picking.canvasTarget, " ")
  picking.cy.getElementById("n_4").emit({ type: "tap", originalEvent: { shiftKey: true } })
  const pickedClasses = picking.cy.nodes(".pick").map((n) => n.id()).sort()
  const pickStatus = picking.statusTarget.textContent
  picking.cy.getElementById("n_4").emit({ type: "tap", originalEvent: { shiftKey: false } })
  document.dispatchEvent(new CustomEvent("woods-map:graph-pick-clear"))
  const pick = { events: picks.slice(), classes: pickedClasses, status: pickStatus, openedOnTap: picking.openedOnTap === true,
    cleared: picking.cy.nodes(".pick").length }
  const off = mount("not-picking")
  off.draw(cytoscape, small)
  off.canvasTarget.focus()
  pick.offHandled = press(off.canvasTarget, " ")
  pick.offEvents = picks.length - pick.events.length
  document.removeEventListener("woods-map:graph-pick", onPick)
  picking.disconnect()

  // On the full-screen page a node re-centres the page: the identifier is a query value.
  blasted.unitUrlValue = "/woods/graph?centre=__identifier__&type=__type__&depth=2"
  const recentre = blasted.unitUrl({ type: "route", identifier: "GET /users/:id?x=1&y" })

  // The first view at the readable zoom (D-30) of a neighbourhood wider than the canvas: the PrintRun
  // extent at depth 2 on a 1042px canvas. It shows one whole side when this unit stays in the middle half
  // of the canvas, and keeps this unit centred when neither side can show in full.
  const View = big.constructor
  const placed = (box) => {
    const v = View.view(box, [{ x: box.x1, y: 0 }, { x: 0, y: 0 }, { x: box.x2, y: 0 }], { x: 0, y: 0 }, 1042, 676, 0.75)
    const at = (x) => v.pan.x + v.zoom * x
    return { zoom: v.zoom, focus: at(0), left: at(box.x1), right: at(box.x2) }
  }
  const asymmetric = placed({ x1: -1038, y1: -257, x2: 868, y2: 256 })
  const huge = placed({ x1: -5000, y1: -257, x2: 5000, y2: 256 })
  const crop = {
    oneSide: asymmetric.left >= 0 || asymmetric.right <= 1042,
    focusMiddle: asymmetric.focus >= 1042 / 4 && asymmetric.focus <= 1042 * 3 / 4,
    readable: asymmetric.zoom === 0.75,
    hugeCentred: Math.abs(huge.focus - 521) < 1
  }

  // Fixed-frame metric lenses (WDS-272 / #208, D-32): switching lenses keeps
  // every node's position, box size, outer bounds/border width, viewport
  // zoom/pan and selection invariant; active metric lenses own node fill
  // (including on focus, changed and timeline nodes) while focus/change/
  // timeline cues remain on borders/overlays, and missing metrics stay neutral
  // dashed unknown across themes. Type lens preserves its original fills.
  const rgbNorm = (ctrl, color) => {
    const parts = ctrl.rgb(color)
    return parts ? `rgb(${parts[0]}, ${parts[1]}, ${parts[2]})` : String(color || "").trim()
  }
  const metricData = neighbourhood(7, 6)
  metricData.elements.nodes[0].data.commit_count = 12
  metricData.elements.nodes[0].data.loc = null
  metricData.elements.nodes[0].data.pagerank = 0.05
  metricData.elements.nodes[1].data.commit_count = 0
  metricData.elements.nodes[1].data.loc = 45
  metricData.elements.nodes[1].data.pagerank = 0.01
  metricData.elements.nodes[2].data.commit_count = null
  metricData.elements.nodes[2].data.loc = null
  metricData.elements.nodes[2].data.pagerank = null
  metricData.elements.nodes[3].data.commit_count = null
  metricData.elements.nodes[3].data.loc = 90
  metricData.elements.nodes[3].data.pagerank = 0.03
  metricData.elements.nodes[4].data.commit_count = null
  metricData.elements.nodes[4].data.loc = 150
  metricData.elements.nodes[4].data.pagerank = 0.02
  metricData.elements.nodes[5].data.commit_count = 24
  metricData.elements.nodes[5].data.loc = 320
  metricData.elements.nodes[5].data.pagerank = 0.08
  metricData.elements.nodes[6].data.commit_count = 4
  metricData.elements.nodes[6].data.loc = 10
  metricData.elements.nodes[6].data.pagerank = 0.005
  const lensed = mount("lensed", {
    emphasisValue: "range",
    hasEmphasisValue: true,
    blastValue: [{ identifier: "Generated::Unit3", type: metricData.elements.nodes[3].data.type, distance: 0 }],
    hasTimelineValue: true,
    timelineValue: [{ sha: "ccccccc", date: "2026-10-02", message: "tl", units: [{ identifier: "Generated::Unit4", type: metricData.elements.nodes[4].data.type }] }]
  })
  const lensScrub = document.createElement("div")
  lensScrub.hidden = true
  lensScrub.innerHTML = '<input type="range" min="0" max="0" value="0"><input type="range" min="0" max="0" value="0"><output></output>'
  lensed.element.appendChild(lensScrub)
  Object.assign(lensed, {
    scrubTarget: lensScrub, hasScrubTarget: true,
    scrubFromTarget: lensScrub.children[0], scrubToTarget: lensScrub.children[1],
    windowTarget: lensScrub.children[2]
  })
  lensed.draw(cytoscape, metricData)
  lensed.tintWindow(0, 0)
  lensed.select("n_6")
  const snapFrame = () => ({
    zoom: lensed.cy.zoom(),
    pan: { x: Math.round(lensed.cy.pan().x * 100), y: Math.round(lensed.cy.pan().y * 100) },
    selected: lensed.selectedId,
    geom: lensed.cy.nodes().map((n) => {
      const bb = n.boundingBox({ includeLabels: false, includeOverlays: false })
      return [
        n.id(), Math.round(n.position().x), Math.round(n.position().y),
        n.width(), n.height(),
        Number(n.outerWidth().toFixed(2)), Number(n.outerHeight().toFixed(2)),
        n.style("border-width"),
        Number(bb.x1.toFixed(2)), Number(bb.y1.toFixed(2)),
        Number(bb.w.toFixed(2)), Number(bb.h.toFixed(2))
      ]
    })
  })
  const expectedStateFills = (ctrl) => {
    const t = ctrl.tokens()
    const panel = ctrl.rgb(t.panel), select = ctrl.rgb(t.select), mod = ctrl.rgb(t.mod)
    return {
      panel: rgbNorm(ctrl, t.panel),
      select: rgbNorm(ctrl, t.select),
      mod: rgbNorm(ctrl, t.mod),
      focusFill: rgbNorm(ctrl, select && panel ? ctrl.mix(select, panel, 0.24) : t.panel),
      changedFill: rgbNorm(ctrl, mod && panel ? ctrl.mix(mod, panel, 0.22) : t.panel)
    }
  }
  const checkMetricStyles = (ctrl) => {
    const f = expectedStateFills(ctrl)
    const nFocus = ctrl.cy.getElementById("n_0")
    const nZero = ctrl.cy.getElementById("n_1")
    const nUnknown = ctrl.cy.getElementById("n_2")
    const nChg = ctrl.cy.getElementById("n_3")
    const nTl = ctrl.cy.getElementById("n_4")
    const nKnown = ctrl.cy.getElementById("n_5")
    const bg = (n) => rgbNorm(ctrl, n.style("background-color"))
    const bd = (n) => rgbNorm(ctrl, n.style("border-color"))
    return {
      focusUsesMetricFill: bg(nFocus) === rgbNorm(ctrl, nFocus.data("fill")) && bg(nFocus) !== f.focusFill && bg(nFocus) !== f.panel,
      focusKeepsOutline: bd(nFocus) === f.select && nFocus.style("border-width") === "3px",
      knownZeroTinted: bg(nZero) === rgbNorm(ctrl, nZero.data("fill")) && bg(nZero) !== f.panel && nZero.style("border-style") === "solid" && nZero.style("border-width") === "1.25px",
      plainUnknownNeutral: bg(nUnknown) === f.panel && nUnknown.style("border-style") === "dashed" && nUnknown.style("border-width") === "1.25px",
      changedUnknownNeutral: bg(nChg) === f.panel && bg(nChg) !== f.changedFill && bd(nChg) === f.mod && nChg.style("border-width") === "2.5px" && nChg.style("border-style") === "dashed",
      timelineUnknownNeutral: bg(nTl) === f.panel && bg(nTl) !== f.changedFill && bd(nTl) === f.mod && nTl.style("border-width") === "2.5px" && nTl.style("border-style") === "dashed",
      ordinaryKnownMetric: bg(nKnown) === rgbNorm(ctrl, nKnown.data("fill")) && bg(nKnown) !== f.panel && bg(nKnown) !== bg(nZero) && nKnown.style("border-style") === "solid" && nKnown.style("border-width") === "1.25px",
      panel: f.panel
    }
  }
  const typeFillsBefore = expectedStateFills(lensed)
  const typeBoundaryDashed =
    lensed.cy.getElementById("n_3").style("border-style") === "dashed" &&
    lensed.cy.getElementById("n_2").style("border-style") === "solid"
  const typeNode0Fill = rgbNorm(lensed, lensed.cy.getElementById("n_0").style("background-color"))
  const typeLensPreservedBefore =
    typeNode0Fill === typeFillsBefore.focusFill &&
    rgbNorm(lensed, lensed.cy.getElementById("n_3").style("background-color")) === typeFillsBefore.changedFill &&
    rgbNorm(lensed, lensed.cy.getElementById("n_4").style("background-color")) === typeFillsBefore.changedFill
  const beforeLens = JSON.stringify(snapFrame())
  lensed.setLens("churn")
  const afterChurn = JSON.stringify(snapFrame())
  const churnDarkStyles = checkMetricStyles(lensed)
  const churnUnknown = lensed.cy.getElementById("n_2").hasClass("metric-unknown")
  const churnKnownZero = !lensed.cy.getElementById("n_1").hasClass("metric-unknown")
  const churnUnknownBoundaryDashed =
    lensed.cy.getElementById("n_3").hasClass("metric-unknown") &&
    lensed.cy.getElementById("n_3").style("border-style") === "dashed" &&
    lensed.cy.getElementById("n_3").data("label").includes("+7 hidden")
  const churnNote = lensed.legendNoteTarget.textContent
  lensed.select("n_1")
  const churnZeroStatus = lensed.statusTarget.textContent
  lensed.select("n_6")
  document.body.dataset.theme = "light"
  lensed.restyle()
  const churnLightStyles = checkMetricStyles(lensed)
  const themeSwitched = churnLightStyles.panel !== churnDarkStyles.panel
  document.body.dataset.theme = "dark"
  lensed.restyle()
  lensed.setLens("loc")
  const afterLoc = JSON.stringify(snapFrame())
  const locFills = expectedStateFills(lensed)
  const locFocusUnknownNeutral =
    rgbNorm(lensed, lensed.cy.getElementById("n_0").style("background-color")) === locFills.panel &&
    rgbNorm(lensed, lensed.cy.getElementById("n_0").style("background-color")) !== locFills.focusFill &&
    lensed.cy.getElementById("n_0").style("border-style") === "dashed" &&
    lensed.cy.getElementById("n_0").style("border-width") === "3px"
  const locChangedKnownMetric =
    rgbNorm(lensed, lensed.cy.getElementById("n_3").style("background-color")) === rgbNorm(lensed, lensed.cy.getElementById("n_3").data("fill")) &&
    rgbNorm(lensed, lensed.cy.getElementById("n_3").style("background-color")) !== locFills.changedFill &&
    rgbNorm(lensed, lensed.cy.getElementById("n_3").style("border-color")) === locFills.mod &&
    lensed.cy.getElementById("n_3").style("border-width") === "2.5px" &&
    lensed.cy.getElementById("n_3").style("border-style") === "solid" &&
    lensed.cy.getElementById("n_3").data("label").includes("+7 hidden")
  const locTimelineKnownMetric =
    rgbNorm(lensed, lensed.cy.getElementById("n_4").style("background-color")) === rgbNorm(lensed, lensed.cy.getElementById("n_4").data("fill")) &&
    rgbNorm(lensed, lensed.cy.getElementById("n_4").style("background-color")) !== locFills.changedFill &&
    rgbNorm(lensed, lensed.cy.getElementById("n_4").style("border-color")) === locFills.mod &&
    lensed.cy.getElementById("n_4").style("border-width") === "2.5px" &&
    lensed.cy.getElementById("n_4").style("border-style") === "solid"
  const sizeNote = lensed.legendNoteTarget.textContent
  const sizeKeySpan = lensed.lensKeyTarget.querySelector('[data-lens-key="loc"]')
  const sizeKeyVisible = Boolean(sizeKeySpan) && getComputedStyle(sizeKeySpan).visibility === "visible" && sizeKeySpan.textContent.includes("Source-file nonblank LOC")
  lensed.select("n_3")
  const sizeStatus = lensed.statusTarget.textContent
  lensed.select("n_6")
  lensed.setLens("pagerank")
  const afterPagerank = JSON.stringify(snapFrame())
  const weightFills = expectedStateFills(lensed)
  const weightStyles = {
    knownFillDistinct:
      rgbNorm(lensed, lensed.cy.getElementById("n_0").style("background-color")) === rgbNorm(lensed, lensed.cy.getElementById("n_0").data("fill")) &&
      rgbNorm(lensed, lensed.cy.getElementById("n_0").style("background-color")) !== typeNode0Fill &&
      rgbNorm(lensed, lensed.cy.getElementById("n_0").style("background-color")) !== weightFills.panel &&
      lensed.cy.getElementById("n_0").style("border-style") === "solid" &&
      !lensed.cy.getElementById("n_0").hasClass("metric-unknown"),
    knownBoundarySolid:
      !lensed.cy.getElementById("n_3").hasClass("metric-unknown") &&
      lensed.cy.getElementById("n_3").style("border-style") === "solid" &&
      lensed.cy.getElementById("n_3").data("label").includes("+7 hidden"),
    nullUnknownDashed:
      lensed.cy.getElementById("n_2").hasClass("metric-unknown") &&
      rgbNorm(lensed, lensed.cy.getElementById("n_2").style("background-color")) === weightFills.panel &&
      lensed.cy.getElementById("n_2").style("border-style") === "dashed"
  }
  lensed.setLens("type")
  const afterType = JSON.stringify(snapFrame())
  // DOM canvas stage rect invariance across all lens switches at narrow and normal panel widths.
  const domStageInvariant = [342, 390, 450, 500, 550, 640, 800].every((w) => {
    lensed.panelTarget.style.width = `${w}px`
    lensed.setLens("type", { announce: false })
    const base = lensed.canvasTarget.getBoundingClientRect()
    return ["pagerank", "churn", "loc", "type"].every((lens) => {
      lensed.setLens(lens, { announce: false })
      const cur = lensed.canvasTarget.getBoundingClientRect()
      return cur.top === base.top && cur.height === base.height && cur.width === base.width
    })
  })
  lensed.panelTarget.style.width = ""
  const typeLensRestored =
    rgbNorm(lensed, lensed.cy.getElementById("n_0").style("background-color")) === typeFillsBefore.focusFill &&
    rgbNorm(lensed, lensed.cy.getElementById("n_3").style("background-color")) === typeFillsBefore.changedFill &&
    rgbNorm(lensed, lensed.cy.getElementById("n_4").style("background-color")) === typeFillsBefore.changedFill
  const checkSelectedMarked = (ctrl, nodeId, markClass, { metric, unknown }) => {
    const f = expectedStateFills(ctrl)
    const node = ctrl.cy.getElementById(nodeId)
    const snap = () => ({
      bg: rgbNorm(ctrl, node.style("background-color")),
      border: rgbNorm(ctrl, node.style("border-color")),
      borderWidth: node.style("border-width"),
      borderStyle: node.style("border-style"),
      overlayColor: rgbNorm(ctrl, node.style("overlay-color")),
      overlayOpacity: Number.parseFloat(node.style("overlay-opacity")),
      outerW: Number(node.outerWidth().toFixed(2)),
      outerH: Number(node.outerHeight().toFixed(2))
    })
    ctrl.select(nodeId)
    const withMark = snap()
    node.removeClass(markClass)
    const withoutMark = snap()
    node.addClass(markClass)
    const expectedBg = metric ? (unknown ? f.panel : rgbNorm(ctrl, node.data("fill"))) : f.changedFill
    const fillOk = metric
      ? (withMark.bg === expectedBg && withMark.bg === withoutMark.bg && withMark.bg !== f.changedFill && (unknown || withMark.bg !== f.panel))
      : (withMark.bg === f.changedFill && withoutMark.bg === rgbNorm(ctrl, node.data("fill")) && withMark.bg !== withoutMark.bg)
    // Type keeps dashed boundary outlines; metric lenses reserve dashes for unknown values.
    const styleExpected = metric ? (unknown ? "dashed" : "solid") : (node.hasClass("boundary") ? "dashed" : "solid")
    return {
      cueDistinct: withMark.border === f.mod && withoutMark.border === f.select && withMark.border !== withoutMark.border,
      selectionPreserved: withMark.overlayColor === f.select && withMark.overlayOpacity > 0 &&
        withoutMark.overlayColor === f.select && withoutMark.overlayOpacity > 0 &&
        withMark.borderWidth === "3px" && withoutMark.borderWidth === "3px",
      fillPrecedence: fillOk && withMark.borderStyle === styleExpected && withoutMark.borderStyle === styleExpected,
      geometryInvariant: withMark.outerW === withoutMark.outerW && withMark.outerH === withoutMark.outerH
    }
  }
  const selectedMarked = {}
  for (const theme of ["dark", "light"]) {
    document.body.dataset.theme = theme
    lensed.restyle()
    lensed.setLens("type")
    const typeChg = checkSelectedMarked(lensed, "n_3", "chg", { metric: false, unknown: false })
    const typeTl = checkSelectedMarked(lensed, "n_4", "tl", { metric: false, unknown: false })
    lensed.setLens("churn")
    const churnChg = checkSelectedMarked(lensed, "n_3", "chg", { metric: true, unknown: true })
    const churnTl = checkSelectedMarked(lensed, "n_4", "tl", { metric: true, unknown: true })
    lensed.setLens("loc")
    const locChg = checkSelectedMarked(lensed, "n_3", "chg", { metric: true, unknown: false })
    const locTl = checkSelectedMarked(lensed, "n_4", "tl", { metric: true, unknown: false })
    selectedMarked[theme] = { typeChg, typeTl, churnChg, churnTl, locChg, locTl }
  }
  document.body.dataset.theme = "dark"
  lensed.restyle()
  lensed.select("n_3")
  const markedBeforeLens = JSON.stringify(snapFrame())
  lensed.setLens("churn")
  const markedAfterChurn = JSON.stringify(snapFrame())
  lensed.setLens("loc")
  const markedAfterLoc = JSON.stringify(snapFrame())
  lensed.setLens("type")
  const markedAfterType = JSON.stringify(snapFrame())
  const selectedMarkedFixedFrame =
    markedBeforeLens === markedAfterChurn &&
    markedBeforeLens === markedAfterLoc &&
    markedBeforeLens === markedAfterType
  lensed.setLens("churn")
  lensed.select("n_2")
  const churnStatus = lensed.statusTarget.textContent
  lensed.setLens("type")
  const lenses = {
    available: lensed.availableLenses,
    smallAvailable: routed.availableLenses,
    fixedFrame: beforeLens === afterChurn && beforeLens === afterLoc && beforeLens === afterPagerank && beforeLens === afterType,
    domStageInvariant,
    typeBoundaryDashed,
    typeLensPreserved: typeLensPreservedBefore && typeLensRestored,
    weightStyles,
    churnDark: churnDarkStyles,
    churnLight: churnLightStyles,
    churnUnknownBoundaryDashed,
    selectedMarked,
    selectedMarkedFixedFrame,
    themeSwitched,
    locFocusUnknownNeutral,
    locChangedKnownMetric,
    locTimelineKnownMetric,
    sizeStatus,
    sizeNote,
    sizeKeyVisible,
    churnUnknown,
    churnKnownZero,
    churnZeroStatus,
    churnStatus,
    churnNote,
    clearedUnknownOnType: lensed.cy.nodes(".metric-unknown").length === 0 && lensed.cy.nodes(".metric-lens").length === 0
  }

  // Deterministic namespace abbreviation & collision disambiguation: preserves
  // distinguishing leaf identifiers, disambiguates collisions and exposes full
  // identifiers in status announcements.
  const longData = neighbourhood(5, 4)
  longData.elements.nodes[1].data.identifier = "Admin::Billing::Subscriptions::InvoicesController"
  longData.elements.nodes[1].data.label = longData.elements.nodes[1].data.identifier
  longData.elements.nodes[2].data.identifier = "Enterprise::Billing::Submodule::VeryLongIntermediateName::Invoice"
  longData.elements.nodes[2].data.label = longData.elements.nodes[2].data.identifier
  longData.elements.nodes[3].data.identifier = "Enterprise::Banking::Submodule::VeryLongIntermediateName::Invoice"
  longData.elements.nodes[3].data.label = longData.elements.nodes[3].data.identifier
  longData.elements.nodes[4].data.identifier = "admin/billing/subscriptions/invoices/summary_report_view.html.erb"
  longData.elements.nodes[4].data.label = longData.elements.nodes[4].data.identifier
  const abbrev = mount("abbrev")
  abbrev.draw(cytoscape, longData)
  const short1 = abbrev.shortLabels.get("n_1")
  const short2 = abbrev.shortLabels.get("n_2")
  const short3 = abbrev.shortLabels.get("n_3")
  const short4 = abbrev.shortLabels.get("n_4")
  abbrev.select("n_2")
  const crossNames = ["Alpha", "Charlie"].flatMap((a) => ["Beta" + "x".repeat(50), "Bravo" + "x".repeat(50)].map((b) => `${a}::${b}::Leaf`))
  const crossResolved = [...View.abbreviateLabels(crossNames.map((identifier, i) => ({ data: { id: `cg_${i}`, identifier, type: "model" } }))).values()]
  const lockedResolved = View.abbreviateLabels([
    { data: { id: "u_0", identifier: "Foo::…::Leaf", type: "model" } },
    { data: { id: "u_1", identifier: `Foo::${"x".repeat(50)}::Leaf`, type: "model" } },
    { data: { id: "u_2", identifier: `Foz::${"x".repeat(50)}::Leaf`, type: "model" } }
  ])
  const abbreviation = {
    preservesLeaf: short1.endsWith("InvoicesController") && short2.endsWith("Invoice") && short3.endsWith("Invoice") && short4.endsWith("summary_report_view.html.erb"),
    disambiguatesCollision: short2 !== short3 && short2.includes("Billing") && short3.includes("Banking"),
    exposesFullStatus: abbrev.statusTarget.textContent.includes("Enterprise::Billing::Submodule::VeryLongIntermediateName::Invoice"),
    globalCrossGroupUnique: crossResolved.length === 4 && new Set(crossResolved).size === 4 && crossResolved.every((l) => l.length <= 44),
    globalLockedCollisionUnique: lockedResolved.get("u_0") === "Foo::…::Leaf" && new Set(lockedResolved.values()).size === 3
  }

  // Owned reachable parallel/overlapping edge picking: tapping a parallel edge
  // opens the edge picker with a distinct button per edge in deterministic
  // order; selecting one lights only that edge; Escape closes; `e` opens from
  // keyboard; colliding same-identifier / different-type endpoints remain
  // distinct in button text, deterministic IDs, status announcements, and
  // across lens switches.
  routed.cy.getElementById("p1").emit({ type: "tap", renderedPosition: routed.cy.getElementById("p1").renderedMidpoint() })
  const pickedButtons = Array.from(routed.edgePickerListTarget.querySelectorAll("button")).map((b) => b.dataset.edgeId)
  routed.selectEdge(pickedButtons[0])
  const selectedLit = routed.cy.edges(".lit").map((e) => e.id())
  const selectedStatus = routed.statusTarget.textContent
  routed.edgePickerListTarget.querySelector("button").focus()
  press(document.activeElement, "Escape")
  const closedAfterEscape = routed.edgePickerTarget.hidden && routed.selectedEdgeId === null && document.activeElement === routed.canvasTarget
  routed.select("n_0")
  press(routed.canvasTarget, "e")
  const openedByKey = !routed.edgePickerTarget.hidden && routed.edgePickerListTarget.querySelectorAll("button").length > 0

  const colliding = {
    schema_version: 1,
    query: { centre: "Focus", type: "model", depth: 1, direction: "dependencies", types: null, via: null, package: null, node_limit: 300, edge_limit: 1000 },
    provenance: { generation: 3, analysis_scope: "identifier" },
    elements: {
      nodes: [
        { data: { id: "c_focus", identifier: "Focus", label: "Focus", type: "model", type_label: "model", focus: true, pagerank: 0.04, commit_count: 8 } },
        { data: { id: "c_shared_model", identifier: "Shared", label: "Shared", type: "model", type_label: "model", focus: false, pagerank: 0.02, commit_count: 3 } },
        { data: { id: "c_shared_job", identifier: "Shared", label: "Shared", type: "job", type_label: "job", focus: false, pagerank: 0.01, commit_count: null } }
      ],
      edges: [
        { data: { id: "ce_model", source: "c_focus", target: "c_shared_model", via: "code_reference", via_label: "references", depth: 1, through: null, cross_database: null } },
        { data: { id: "ce_job", source: "c_focus", target: "c_shared_job", via: "code_reference", via_label: "references", depth: 1, through: null, cross_database: null } }
      ]
    },
    truncation: { truncated: false, node_limit: 300, edge_limit: 1000, total_nodes: 3, total_edges: 2, omitted_nodes: 0, omitted_edges: 0, boundaries: [] }
  }
  const colCtrl = mount("colliding-edges")
  colCtrl.listTarget.querySelector("tbody").insertAdjacentHTML("beforeend", '<tr data-edge="ce_model"><td><a href="#m">m</a></td></tr>')
  colCtrl.draw(cytoscape, colliding)
  colCtrl.select("c_focus")
  press(colCtrl.canvasTarget, "e")
  const colBtns = Array.from(colCtrl.edgePickerListTarget.querySelectorAll("button"))
  const colNames = colBtns.map((b) => b.textContent.trim())
  const colDomIds = colBtns.map((b) => b.id)
  const colEdgeIds = colBtns.map((b) => b.dataset.edgeId)
  colCtrl.pickEdge({ currentTarget: colBtns[0] })
  const firstPickStatus = colCtrl.statusTarget.textContent
  const firstPickLit = colCtrl.cy.edges(".lit").map((e) => e.id())
  const firstPickPressed = colBtns.map((b) => b.getAttribute("aria-pressed")).join(",")
  colBtns[0].focus()
  press(colBtns[0], "ArrowDown")
  const keyboardMovedToSecond = document.activeElement === colBtns[1]
  colCtrl.pickEdge({ currentTarget: colBtns[1] })
  const secondPickStatus = colCtrl.statusTarget.textContent
  const secondPickLit = colCtrl.cy.edges(".lit").map((e) => e.id())
  const secondPickPressed = colBtns.map((b) => b.getAttribute("aria-pressed")).join(",")
  colCtrl.setLens("churn")
  const lensPressed = colBtns.map((b) => b.getAttribute("aria-pressed")).join(",")
  const lensPreservedEdge =
    colCtrl.selectedEdgeId === "ce_model" &&
    colCtrl.cy.edges(".lit").map((e) => e.id()).join(",") === "ce_model" &&
    lensPressed === "false,true" &&
    colCtrl.statusTarget.textContent.includes("Shared (model)") &&
    colCtrl.statusTarget.textContent.includes("Churn lens active")
  const focusedRowsBeforeCanvasFocus = colCtrl.listTarget.querySelectorAll("tr.focus").length
  colBtns[1].focus()
  colCtrl.canvasTarget.focus()
  const nodeFocusClearsEdgeState =
    focusedRowsBeforeCanvasFocus === 1 &&
    colCtrl.selectedEdgeId === null &&
    colBtns.every((b) => b.getAttribute("aria-pressed") === "false") &&
    colCtrl.listTarget.querySelectorAll("tr.focus").length === 0 &&
    document.activeElement === colCtrl.canvasTarget

  // Actual rendered self-loop proximity on chained quadratic Bézier curve (fine 10px & coarse 16px).
  const selfEdge = looped.cy.getElementById("e_self")
  const otherLoopEdge = looped.cy.edges().filter((e) => e.id() !== "e_self")[0]
  const selfPoly = looped.edgePolyline(selfEdge)
  const selfMid = selfEdge.renderedMidpoint()
  const selfSrc = selfEdge.renderedSourceEndpoint()
  const selfTgt = selfEdge.renderedTargetEndpoint()
  const chordMid = { x: (selfSrc.x + selfTgt.x) / 2, y: (selfSrc.y + selfTgt.y) / 2 }
  const selfCtrls = selfEdge.renderedControlPoints()
  const tanDx = selfCtrls[1].x - selfCtrls[0].x
  const tanDy = selfCtrls[1].y - selfCtrls[0].y
  let normDx = -tanDy
  let normDy = tanDx
  if (normDx * (selfMid.x - chordMid.x) + normDy * (selfMid.y - chordMid.y) < 0) {
    normDx = -normDx
    normDy = -normDy
  }
  const normLen = Math.hypot(normDx, normDy) || 1
  const offset12 = { x: selfMid.x + (normDx / normLen) * 12, y: selfMid.y + (normDy / normLen) * 12 }
  const origMatchMedia = window.matchMedia
  let loopFineRejects12 = false
  let loopCoarseHits12 = false
  try {
    window.matchMedia = () => ({ matches: false })
    loopFineRejects12 = !looped.edgesNearTap(otherLoopEdge, offset12).some((e) => e.id === "e_self")
    window.matchMedia = () => ({ matches: true })
    loopCoarseHits12 = looped.edgesNearTap(otherLoopEdge, offset12).some((e) => e.id === "e_self")
  } finally {
    window.matchMedia = origMatchMedia
  }
  const selfLoopProximity = {
    sampledCurve: selfPoly.length > 2,
    hitsRenderedArc: looped.edgesNearTap(otherLoopEdge, selfMid).some((e) => e.id === "e_self"),
    excludesOffArcChord: !looped.edgesNearTap(otherLoopEdge, chordMid).some((e) => e.id === "e_self"),
    fineRejects12: loopFineRejects12,
    coarseHits12: loopCoarseHits12
  }

  // Coarse pointer CSS cascade check: coarse 44px rule for picker items and Close sits after narrow container rules;
  // fine pointer keeps compact sizing.
  const fineItemMinH = getComputedStyle(colBtns[0]).minHeight
  const fineCloseH = colCtrl.edgePickerTarget.querySelector(".edge-picker-head .tool").getBoundingClientRect().height
  const cssRules = Array.from(document.styleSheets).flatMap((sheet) => {
    try { return Array.from(sheet.cssRules || []) } catch (_e) { return [] }
  })
  const narrowPickerIdx = cssRules.findIndex((r) => /max-width:\s*639px/.test(r.cssText || "") && r.cssText.includes(".edge-pick-item"))
  const coarsePickerIdx = cssRules.findIndex((r) => /pointer:\s*coarse/.test(r.cssText || "") && r.cssText.includes(".edge-pick-item") && r.cssText.includes(".edge-picker-head .tool") && r.cssText.includes("44px"))
  const coarseCascade = {
    finePreserved: fineItemMinH === "28px" && fineCloseH < 44,
    coarseOverridesNarrowAndClose: narrowPickerIdx >= 0 && coarsePickerIdx > narrowPickerIdx
  }

  const edgePicking = {
    pickerShown: pickedButtons.length === 2,
    buttons: pickedButtons,
    selectedLit,
    selectedStatus,
    closedAfterEscape,
    openedByKey,
    collisionDistinctNames: colNames.length === 2 && new Set(colNames).size === 2 &&
      colNames.some((n) => n.includes("Shared (job)")) && colNames.some((n) => n.includes("Shared (model)")),
    collisionDeterministicIds: colDomIds.length === 2 && new Set(colDomIds).size === 2 &&
      colDomIds.every((id) => id.includes("edge-pick-")) && colEdgeIds.join(",") === "ce_job,ce_model",
    collisionStatusesDistinct: firstPickStatus !== secondPickStatus &&
      firstPickStatus.includes("Focus (model)") && firstPickStatus.includes("Shared (job)") &&
      secondPickStatus.includes("Focus (model)") && secondPickStatus.includes("Shared (model)"),
    collisionLit: firstPickLit.join(",") === "ce_job" && secondPickLit.join(",") === "ce_model",
    exclusivePressedStates: firstPickPressed === "true,false" && secondPickPressed === "false,true" && lensPressed === "false,true",
    keyboardMovedToSecond,
    lensPreservedEdge,
    nodeFocusClearsEdgeState,
    selfLoopProximity,
    coarseCascade
  }

  // Width-bounded focus magnification on 390px canvas (D-32): short names cap
  // at 1.45x; wide/long-namespace/metadata-heavy cards scale down so rendered
  // text bounds fit with incident-edge margin; toggling restores previous view.
  narrow.select(narrow.focusId)
  narrow.focusZoom()
  const zoomedLevel = narrow.cy.zoom()
  const zoomedNode = narrow.cy.getElementById(narrow.focusId)
  const zoomedBox = zoomedNode.renderedBoundingBox({ includeLabels: true, includeOverlays: false })
  narrow.focusZoom()

  const wideNarrowData = neighbourhood(4, 3)
  wideNarrowData.elements.nodes[0].data.identifier = "Enterprise::Billing::Submodule::VeryLongIntermediateName::Invoice"
  wideNarrowData.elements.nodes[0].data.label = wideNarrowData.elements.nodes[0].data.identifier
  wideNarrowData.elements.nodes[0].data.type = "view_template"
  wideNarrowData.elements.nodes[0].data.type_label = "view template"
  wideNarrowData.elements.nodes[0].data.hub = true
  wideNarrowData.elements.nodes[0].data.cycle = true
  wideNarrowData.elements.nodes[0].data.bridge_score = 0.42
  wideNarrowData.elements.nodes[1].data.identifier = "admin/billing/subscriptions/invoices/summary_report_view.html.erb"
  wideNarrowData.elements.nodes[1].data.label = wideNarrowData.elements.nodes[1].data.identifier
  wideNarrowData.elements.nodes[1].data.type = "view_template"
  wideNarrowData.elements.nodes[1].data.type_label = "view template"
  wideNarrowData.truncation.boundaries = [{ node_id: "n_0", hidden_nodes: 12, hidden_edges: 18 }]
  const narrowWide = mount("narrow-wide")
  narrowWide.canvasTarget.style.width = "390px"
  narrowWide.draw(cytoscape, wideNarrowData)
  narrowWide.select("n_0")
  narrowWide.cy.viewport({ zoom: 0.92, pan: { x: 45.125, y: 140.625 } })
  const prevView = { zoom: narrowWide.cy.zoom(), pan: { ...narrowWide.cy.pan() } }
  narrowWide.focusZoom()
  narrowWide.cy.renderer().render()
  const metaFocusZoom = narrowWide.cy.zoom()
  const metaBox = narrowWide.cy.getElementById("n_0").renderedBoundingBox({ includeLabels: true, includeOverlays: false })
  press(narrowWide.canvasTarget, "e")
  const incidentEdgesAccessible = !narrowWide.edgePickerTarget.hidden && narrowWide.edgePickerListTarget.querySelectorAll("button").length > 0
  narrowWide.closeEdgePicker({ restoreFocus: false })
  narrowWide.focusZoom()
  const returnedToPrevious =
    narrowWide.focusZoomActive === false &&
    narrowWide.cy.zoom() === prevView.zoom &&
    narrowWide.cy.pan().x === prevView.pan.x &&
    narrowWide.cy.pan().y === prevView.pan.y &&
    narrowWide.cy.minZoom() === narrowWide.floor()
  // Active Focus session restores original exact viewport even after changing selection A -> B.
  narrowWide.select("n_0")
  narrowWide.cy.viewport({ zoom: 0.92, pan: { x: 45.125, y: 140.625 } })
  narrowWide.focusZoom()
  narrowWide.select("n_1")
  const pressedWhileSelectionChanged = narrowWide.focusZoomTarget.getAttribute("aria-pressed") === "true"
  narrowWide.focusZoom()
  const restoredAfterSelectionChange =
    pressedWhileSelectionChanged &&
    narrowWide.focusZoomActive === false &&
    narrowWide.focusZoomTarget.getAttribute("aria-pressed") === "false" &&
    narrowWide.focusZoomTargetId === null &&
    narrowWide.cy.zoom() === 0.92 &&
    narrowWide.cy.pan().x === 45.125 &&
    narrowWide.cy.pan().y === 140.625 &&
    narrowWide.cy.minZoom() === narrowWide.floor()
  narrowWide.focusZoom()
  const newSessionRecordsB = narrowWide.focusZoomActive === true && narrowWide.focusZoomTargetId === "n_1"
  const pathBox = narrowWide.cy.getElementById("n_1").renderedBoundingBox({ includeLabels: true, includeOverlays: false })
  narrowWide.focusZoom()
  const wideScale342 = View.focusScale(342, 500)
  const mobileFocus = {
    boundedScale: zoomedLevel > 0 && zoomedLevel <= 1.45,
    fitsViewport: zoomedBox.x1 >= 0 && zoomedBox.x2 <= narrow.cy.width(),
    togglesBack: narrow.focusZoomActive === false,
    wideScaleFits342: wideScale342 <= 342 / 500 && wideScale342 < 1.25,
    metaCardFits390WithLabels: metaFocusZoom <= 1.45 && metaBox.x1 >= 0 && metaBox.x2 <= narrowWide.cy.width() &&
      metaBox.x1 >= 8 && (narrowWide.cy.width() - metaBox.x2) >= 8,
    pathCardFits390WithLabels: pathBox.x1 >= 0 && pathBox.x2 <= narrowWide.cy.width(),
    incidentEdgesAccessible,
    returnedToPrevious,
    restoredAfterSelectionChange,
    newSessionRecordsB
  }

  return {
    crop, readable, restored, forgotten, tinted, ranges, recentre, routes, butterfly, flow, timeline, loop, pick,
    lenses, abbreviation, edgePicking, mobileFocus,
    ms: Number(big.element.dataset.graphRenderMs), wall, calibrationMs, warmMs, timings: big.timings,
    drawn: big.element.dataset.graphDrawn === "true",
    nodes: big.cy.nodes().length, edges: big.cy.edges().length,
    panelVisible: !big.panelTarget.hidden, fallbackVisible: !big.fallbackTarget.hidden, positionsVisible: !big.positionsTarget.hidden,
    canvases: big.canvasTarget.querySelectorAll("canvas").length,
    facts: big.factsTarget.textContent,
    focusSelected: big.byId.get(focusSelected).identifier, handled, rightIsDependency, rightType: right?.type,
    opened, home: big.byId.get(home).identifier, status, lit, listMoved,
    url: big.unitUrl({ type: "route", identifier: "GET /users/:id" })
  }
}

// A failed request leaves the flowchart and the list and says why (asynchronous: run
// under virtual time, in a page of its own).
async function failure() {
  const failed = mount("failed")
  failed.urlValue = "file:///nonexistent/neighbourhood.json"
  await failed.load()
  return { panelVisible: !failed.panelTarget.hidden, fallbackVisible: !failed.fallbackTarget.hidden,
    messageVisible: !failed.messageTarget.hidden, message: failed.messageTarget.textContent, error: failed.element.dataset.graphError || null }
}

const output = (result) => { document.getElementById("result").textContent = JSON.stringify(result) }
try {
  if (location.hash === "#failure") failure().then(output, (error) => output({ error: String(error && error.stack || error) }))
  else output({ ...drawing(cytoscape), injectedStyles: document.querySelectorAll("style#__________cytoscape_stylesheet").length })
} catch (error) {
  output({ error: String(error && error.stack || error) })
}
