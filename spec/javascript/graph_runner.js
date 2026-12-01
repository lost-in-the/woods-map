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
<div class="gcanvas" tabindex="0" role="application" aria-label="Neighbourhood"></div><p class="gstatus" role="status"></p></div>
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
    listTarget: q(".list"), hasListTarget: true, pickValue: false, hasPickValue: true
  }, extra)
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

  return {
    crop, readable, restored, forgotten, tinted, ranges, recentre, routes, butterfly, flow, timeline, loop, pick,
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
