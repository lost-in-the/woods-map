# Changelog

## [Unreleased]

Add a file under `changelog/` instead of editing this section. See `changelog/README.md`.

## [0.1.0] - 2026-12-03

### Added

- Add authenticated neighbourhood JSON with typed elements, pinned provenance, package filters and explicit node/edge truncation; traversal and graph rendering remain unchanged (FR-5, #7 endpoint slice).
- Add contextual keyboard help (`?` and a primary-bar button), focus containment and return, typing/modal guards and Chromium keyboard regressions (NFR-3, #34). Remove the unimplemented source-line j/k hint.
- Add published-metadata facts tiles for jobs, mailers, templates, concerns, serializers and tables, preserving missing/empty/false distinctions (B-4, #34).
- Author filter on the History tab, `/woods/history` and the graph's timeline (woods-map#92, design-study scenario 2 step 4). Every author name is a link that narrows the timeline to that author's commits with `?author=`, matched exactly against the generation's commit table (W-3) as git recorded the name, truncated per D-17 with the full name in the tooltip. The filtered History tab keeps every author in its people rail, links back to all authors, and offers the author's commits across the neighbourhood: `/woods/history` over the unit and the units that change with it. `/woods/history` and the graph's timeline list a window's authors when there are several. The strip, counts and exports follow the filter; a name no commit carries shows an empty state, never a guess.
- Folded root namespace units and `namespace_files` into Landscape Structure, added
  the Base classes table and Unit Subclasses section, and guarded abstract
  ActiveRecord base classes out of database-table schema/ERD claims.
- Design system (woods-map#23): Inter and Fira Code vendored and served beside `fonts.css`; one content digest for the whole asset set; Stimulus vendored with six controllers (scroll cliff, tooltip, subdivided rows, file tree, ☰ sheet, copy); partials for the bar, breadcrumb band, title block, tabs, status bar, banners, empty states, tables with detail blocks and steps, rail, tree, legend, diagram panel and facts tiles; the glyph vocabulary as `WoodsMap::Glyphs`; `/woods/guidelines` renders the C1 to C5 boards from the same partials. Token corrections for AA contrast (woods-map#27) and a faint underline on inline links (woods-map#26).
- Diagrams paste into a GitHub pull-request comment and draw there (closes woods-map#76; D-25 amended; docs/design/notes/pr-comment-share.md).
  - **GitHub's Mermaid:** 11.16.1, from the latest `info` check on record (GitHub Community discussion #70672). `spec/diagrams/github_mermaid_spec.rb` parses all 229 generated texts with that exact build, vendored for the spec only and run in Node in CI. With `WOODS_MAP_BROWSER` it also renders them in Chromium. Every type parses, and no GitHub variant is needed.
  - **Lanes:** the lanes view (`swimlane-beta`) loses its "may not render on GitHub" mark, because 11.16.1 knows it. The mark is now kept for Mermaid 12's `usecase-beta` and `agentflow-beta`.
  - **⎘ copy for PR comment:** on every diagram panel and in each Share menu row. It copies the text in a ```` ```mermaid ```` fence plus one line linking the token-free focus URL, the generation and the `.mmd` URL. A comment over GitHub's 65,536 characters says so instead of offering a broken paste.
  - **`.md` URLs:** every `.mmd` route has a `.md` twin that answers with the comment as `text/markdown`, under the same auth, rate-limit and 422 rules. The Landscape's text routes now follow those rules too: a token in the URL is not exchanged, and they are rate limited.
  - **`config.public_url`** (`WOODS_MAP_PUBLIC_URL`): the address absolute links start at, for maps behind a proxy or on a staging host (docs/DEPLOYMENT.md §5).
  - **Woods side:** woods#826 proposes the same diagrams from the Index MCP server.
- Added the 1–3 hop downstream Triggers & side effects section on Unit pages
  (explicit job enqueue, mailer call, and feature-flag edges), prioritized routed
  RESTful default actions on Passage and Entry Lifecycle, pinned related controllers,
  and surfaced dynamic-dispatch notices when static callers are empty.
- Engine scaffold: configuration, authentication (bearer token, `?token=` and form exchange for a signed cookie, host `authorize` hook, loopback default with a boot warning), the 403 panel and first-run empty state from the States board, status page over one pinned generation, the token sheet served with a content hash, engine-served assets with a literal import map.
- Graph flow overlay and timeline (woods-map#7, A-4, A-6, docs/design/notes/graph-page.md). Both appear on the Graph tab and on `/woods/graph`.
  - **Flows:** the rail lists the precomputed flows that expanded a step of the centre (Woods W-13, `flows/by_unit.json`). `?flow=` lays one over the canvas: each step's unit, and the drawn edge between consecutive steps, are outlined in the link colour. *Play the flow* lights the steps in order; with reduced motion the whole path is lit at once.
  - A side list gives every step with its operation count, whether the canvas draws it, and the edge that reached it. Steps with no graph edge are marked, never invented.
  - Without W-13 readers or published flows, the rail says why.
  - **Timeline:** the commits in the commit table (W-3) that touched the units drawn. Two range inputs choose a window of commits, and the units those commits touched are filled with `--mod`. A *tint* button narrows the window to one commit. Without a script, the commit list names the units.
- Landscape Context and treemap (woods-map#5, docs/design/notes/landscape.md).
  - **Context (C4 level 1)** is its own tab at `/woods/landscape/context`. It shows the host's people (`config.landscape_actors`), the system, and the external systems the index records: mail delivery and object storage from the BehavioralProfile unit, and declared external consumers. The Pele diagram has its Mermaid at `/woods/landscape/context.mmd`. The Structurizr DSL and LikeC4 exports now carry the people and a system context view. The page names its limits: services the code calls are not published (woods#814).
  - **Where the code is** on Hotspots: a Pele treemap of lines of code by Packwerk package and unit type, from `graph_analysis.json` `package_sizes` (woods#810), or the application as one block from node `loc` without packages. Its Mermaid is at `/woods/landscape/treemap.mmd`, which answers 422 without source sizes.
- Landscape, second slice (woods-map#5, docs/design/notes/landscape.md).
  - **Components (C4 level 3):** the board's group control groups application units by Packwerk package, top-level namespace or published domain cluster. Each component box shows its hub and, for a package, its declared dependencies. The component diagram is drawn by Pele, with a relationships table that marks undeclared package edges. Without packages or clusters, the tab names the limit.
  - **Hotspots:** a churn × dependents quadrant and a forward-flow sankey between layers, drawn by Pele. The LOC treemap waits on woods#810.
  - **Share menu** on every tab: the focus URL and the tab's text exports as plain links. The new diagram texts are at `/woods/landscape/components.mmd?group=`, `/quadrant.mmd` and `/sankey.mmd`; a diagram the generation cannot draw answers 422.
- Landscape (`/woods/landscape`, B8-Landscape, B6-Overview, docs/design/notes/landscape.md).
  - **Containers:** C4 level 2 from each unit's container attribution (Woods W-9), with technologies from the BehavioralProfile unit and external systems from configuration and external consumers. Relationships are counted from the published edges between containers. The container diagram is drawn by Pele.
  - **Exports:** the same model as Mermaid, Structurizr DSL and LikeC4 plain text at `/woods/landscape.mmd`, `.dsl` and `.c4` (D-25).
  - **Hotspots:** structure tiles, a churn × dependents ranking, the layer coupling matrix and structural risk.
  - **Domains:** the published domain clusters (woods#799). The full-screen graph's new *clusters* layout boxes each cluster's units.
  - `Landscape` joins the primary bar. People and the application's name are host settings: `config.landscape_actors` and `config.system_name`.
- Lifecycle tab on controllers, jobs and mailers (FR-6, woods-map#91, docs/design/notes/entry-lifecycle.md). The tab draws one entry point's flow with the model chain's sequence, flowchart and lanes views: a controller or mailer action from a picker (`?action_name=`), or a job's `perform`. The flow is the precomputed document when the generation has one (W-14), assembled otherwise.
  - The steps cross async hops, as the Trail's do. They list every operation with its line and the steps' flags.
  - A controller's save runs the model event the Passage ladder reads (`PostsController#create` → `Post@create`), marked "save implies". The Trail does the same.
  - "Open in the Trail" gives the cross-process view. `lifecycle.mmd` takes `action_name` and `view` (D-25).
- M1 follow-ups (#34): a controller **Routes** tab (FR-3): declared routes joined to route units, named-route helpers, action sources, unresolvable-route findings and the units that reach the controller through a route helper (helper- and action-level use is woods#795). **Hover cards** on code references (B-3): type, path, PageRank place, last author and churn, prefetched with the page and shown by the one tooltip at 100 ms and on focus. **Reading settings** (B-15, D-6): lens, opt-in wrap in the single scroll region (D-24), font size and a per-browser editor link that makes *In editor at L…* the Code tab's primary action. The **Share menu** (E-6, E-7, D-25): the token-free focus URL and the page's Mermaid. `y` now copies what the status bar names instead of the breadcrumb path.
- M1 Reading (woods-map#2): `/woods/search` with name, code and path modes, type filters in the rail, matching lines as snippets with line links, and nearest names on an empty result; the search palette (`/` from any page) with grouped hits and a completeness line over `/woods/search/palette`; unit pages for every type under `/woods/units/:type/*identifier` in the C5 frame (breadcrumb band with the file tree behind ☰ files, title block, tabs with one count each, facts tiles, status bar with keys); the Code tab with two lenses (as written; effective class with the schema header and the inlined concerns as folds, the file's own line numbers), remembered per browser, token-coloured syntax, marginalia from the index (foreign keys, resolved chain positions, validations, includes), the outline rail in chain order, every constant reference linked with its confidence (runtime-verified bare, static ○), `p` peek, `j`/`k` lines; Schema, Lifecycle, Graph and History tabs from the B6 boards over model metadata, the resolved callback chains, the dependency graph with its analysis and the per-unit git facts, each with its limits named; drifted and stale banners; the no-such-unit empty state. The bar's freshness words carry Woods' reasons in a tooltip. The code view scrolls as one region with sticky gutters (woods-map#29).
- M2 Passage (woods-map#3): the Passage tab for controllers and mailers (`…/passage?action_name=`), one action at a time: the route with its path and permitted params, the filters whose declared only/except names the action (framework filters hidden and counted), the action's declaration line, the templates the index ties to the action (Woods' `view_render` edge for a controller, the mailer's own template list) with the instance variables and helpers each reads and the partial chain beneath, the response formats and a mailer's layout; the filter matrix of declared scopes with the current action marked; the callback ladder of the model the permitted params build (else the first model referenced) for the event the action name implies, shared with the Lifecycle tab; *copy as Mermaid* for the passage. Per-action assigns, params read, renders and the mismatch flags wait on W-7 (woods#757) and the resolved filter chain and owners on W-8 (woods#758): the page names both as limits and raises no flag it cannot prove.
- M3 close-out (woods-map#5).
  - **Exit check:** `spec/support/m3_exit_check.rb` compares every entry Lifecycle (sequence, flowchart, lanes), model event chain and Schema ER with Woods' flow documents and model metadata. It runs on the fixture in CI, and on any index with `WOODS_MAP_EXIT_INDEX`. The testbed run is in docs/design/notes/m3-exit-check.md.
  - The ER now draws an association to the table its target model reads (`active_storage_attachments`, not `active_storage/attachments`).
  - **External services** (woods#814): Context and Containers draw each service the Gemfile declares a catalogued client gem for, or that the code calls through a client constant. Web and job processes get a relationship to the services their units call.
  - **Schema class diagram:** columns, scopes and own methods, the parent class, included concerns and one hop of associations, beside the ER. Its text is at `schema.mmd?view=class`.
  - **Domains mindmap** of the published clusters, at `/woods/landscape/mindmap.mmd`.
  - Hotspots' treemap can also be sized by unit count or PageRank (`?size=`).
  - **Landscape Status** tab: what the generation publishes for the Landscape and what each fact draws.
- M3, first slice (woods-map#5, D-21): diagram panels draw their Mermaid text with Pele 1.6.0, vendored as `vendor/javascript/pele.js` and loaded on the first panel that needs it. The text stays in the page as the fallback without JavaScript or when Pele refuses it, and *Mermaid text* swaps back to it. Diagrams keep their natural width and scroll sideways (C4), themed by the `--pele-*` tokens of B9-Pele in `tokens.css`, which replace the Mermaid overrides. The Schema ER and the Lifecycle sequence are drawn; the Graph tab gains the neighbourhood flowchart above the list equivalent, with a 150-node budget (R-4); the ER diagram has a 40-table budget and the lifecycle sequence a 150 participant-and-message budget, and each keeps the text and names its budget when exceeded. When Pele refuses a text at render time (over its 50,000-character limit, an unknown syntax), the panel says so in a status line above the text. The lifecycle sequence moves into `Lifecycle#mermaid`, with aliased participants so namespaced names stay valid. ER entities are quoted as written, so a namespaced table (`active_storage/attachments`) is valid Mermaid and a schema-qualified `audit.logs` stays apart from `audit_logs`. A headless render spec draws every generated text from the fixture with the vendored build in Node (`WOODS_MAP_RENDER_SPEC=1` in CI).
- M4b Impact, pre-change mode (woods-map#4): `/woods/impact?focus=…&depth=…` reads the blast radius of a focus set from the graph of one generation (E-9): the focus units with their dependents, PageRank weight and analysis notes; every affected unit within the depth with the path that explains it, the mechanism, the distance and the tests that reach it; the depth, show (no tests, no views), type and mechanism controls of the focus URL grammar (E-6) and *copy focus URL*; the Risks tab runs the four rules one generation allows (hub, bridge, cycle, job without retry) and lists the registry with what each other rule needs; the Tests tab lists the specs mapped to the focus and its direct dependents and the gaps; the Unknown tab reports the unresolved renders, unresolvable routes and volatile dependencies the index recorded and what each layer cannot prove (E-10); the Flows tab names the inverted flow index it waits on (W-13). A range (`?from=&to=`) needs the report Woods publishes with `woods:impact` (W-12) and says so; the Graph tab links a unit's blast radius; the bar gains the Impact entry.
- M5 full-screen graph (`/woods/graph`, docs/design/notes/graph-page.md): the Graph tab's explorer, extracted to `graphs/_explorer`, over the full viewport.
  - Without a centre it lists the published hubs. Clicking a node re-centres the page.
  - `blast=1` tints the units `BlastRadius` reaches, directly or transitively.
  - Dragged positions are kept per generation and query in `localStorage`, with a reset (A-3).
  - `Graph` joins the primary bar.
  - Domain clusters wait on woods#799.
- M5 Graph tab canvas (woods-map#7; FR-5, A-1, A-2, A-5): Cytoscape 3.34.3 is vendored as its unmodified ESM build (`vendor/javascript/cytoscape.esm.min.mjs`, MIT) and loaded on demand by a new `graph` controller. The controller draws the page's own neighbourhood query from `/woods/graph/neighbourhood`. Units are tinted by type from the tokens, sized by PageRank, and marked hub and cycle per identifier; truncated units are dashed. The butterfly layout puts dependents left and dependencies right; the radial layout is Cytoscape's built-in `concentric`. Neither needs a layout extension; fcose and dagre are deferred to woods-map#63. Other controls:
  - click, or Enter on the selection, opens a unit's graph;
  - arrow keys move along the edges, Home returns to this unit, and + / − / 0 zoom and fit;
  - list rows light their edge, and ↑ / ↓ move between them;
  - the toolbar has zoom, fit, copy Mermaid and a *flowchart* toggle.

  The Pele flowchart and the list stay the page without JavaScript and when the fetch fails.
- M6 Trail (woods-map#8, C-1 to C-5): `/woods/trail` follows one entry (a job, a mailer action, a controller action or a model event such as `Post@create`) through Woods' flow and across each `perform_later` and mail delivery into the job or mailer that runs it, in lanes by unit type, with each mailer action's templates.
  - Flags from published facts, each naming its evidence: no `retry_on`/`discard_on` and no `rescue_from` (W-4), conditional callbacks, `if` without else, dynamic dispatch, cross-database edges, hubs, and template ivars the mailer action never assigns.
  - The board is its URL: entry, `pin[]=type:identifier`, `gen` and `hops`, token-free. A retained `gen` is read as the board was made.
  - Pin notes stay in the browser. Graph of pinned reuses the Cytoscape explorer, ERD of pinned the ERD renderer, and co-change reads the commit table (W-3).
  - The Share menu offers the URL and the lanes, graph and ERD as Mermaid with `.mmd` links (D-25). `Trail` joins the primary bar.
- M7 guide (woods-map#9, FR-8). `config.guide_enabled` (off by default) docks a guide panel beside every framed page (B8-Guide). The panel is a RubyLLM 2.1 agent over the Woods Index MCP server: stdio to `woods-mcp` (D-7) or a deployed `woods-mcp-http`, with the twelve read-only tools only.
  - Eight page-aware actions, as overridable prompt templates, plus free questions, seeded with a server-built context: generation, unit, selected lines, action, impact focus or range.
  - Answers stream over server-sent events, with tool cards as calls start and end, and finish as Markdown rendered with links only to known identifiers.
  - Per-answer tool-call, turn and time limits and a per-session token budget, all visible.
  - Conversations are file-backed under `<index_dir>/explorer/chats`.
  - RubyLLM stays out of the gemspec. Below Ruby 3.2, or without `ruby_llm`, the bar shows a disabled Guide button and one notice.
  - The guide refuses non-loopback requests without the token and is rate limited.
- Outlines, permalinks and units lead into their evidence.
  - **Source-line permalinks:** a `#L<n>` address (from an outline entry, a caller, a history hunk or a typed address) scrolls the line into view on load and on later hash changes. The rows that carry the id own no box, so the browser had nothing to scroll to.
  - **Controller outline:** each action links to the line its `action_sources` names and each filter to its recorded declaration line, in this file or the owning file. An entry the generation does not map stays plain text.
  - **Job outline:** `perform(...)` is written as a signature from the published parameter records, with the same label as the facts tile (name, `*`/`**` splat, optional marker, never a default value).
  - **Model outline:** an association links to its target model, with the association kind beside it. This is the declaration's related model, not a resolved call target: the index publishes no resolution for call chains such as `event.deliveries.create!`.
  - **Impact:** a test gap links the unit it names (an identity with no typed unit stays text and says so), and every unit page has an Impact action that opens the blast radius for that unit.
- Passage flags (woods-map#3): with the per-action facts Woods publishes (W-7, woods#757), the Passage tab shows what the action and each filter assign at their lines, the params read, redirects and other responses, the templates the action actually renders, and notes each lexical template ivar mention with no recorded assignment in the analyzed action or filter bodies (the advisory unassigned-ivar-read rule), in the Flags tile, the rail and a finding; a mailer action gets its file and line from the facts. The impact page runs the same rule over the controllers and mailers in reach, from a template focus too. These notes cannot prove a runtime value: helpers, conditions and template-local assignments are not resolved. An index without the facts keeps the previous behaviour and says the rule needs W-7.
- Routes tab: *Reached by a route helper* shows each helper a referencing unit calls and the action it reaches, linked to that action's Passage, from the unit's `route_helper_references` (woods#795). On a generation extracted before them the column reads *not in this generation* and the controller-level limit stays named.
- The Schema tab shows the database delete action beside a Rails `dependent:` finding when the index publishes it: `on_delete cascade`, or `none declared` when the key reports no action. A key without an `on_delete` entry keeps "database delete action not published" (the adapter did not report it).
- The Share menu says what travels, and the Trail can hand off its reasoning.
  - **Share:** the panel states that the link carries the page and its query (entry and pins), not notes, a conclusion or questions, and that a generation or hop count in it is applied again on opening.
  - **Trail:** a conclusion field, an open question field and *Copy handoff summary*. The Markdown is built in the browser from the reader's own notes, with the cited units as token-free focus links and the generation, and goes to the clipboard only. No free text is stored, sent or put in a URL.
- State machine transition callbacks per transition (woods#796).
  - The Lifecycle tab's transitions table gains before, around and after columns. Each callback sits on the transitions its literal scope admits, with its method linked to its line (W-2 method table) and the side effects Woods analysed (`after_failure` reads "on failure").
  - The state diagram, and its `.mmd` text, labels the transitions that carry callbacks.
  - Callbacks whose scope is not literal are listed apart.
  - Generations from before woods#796 keep the raw DSL lines.
- Long pages keep their reading context.
  - **Unit pages:** a one-line bar under the tabs names the unit, its file, the generation (and lens) and links back to the top. It sticks while the page scrolls, never narrows the source, and fragment targets scroll clear of it.
  - **Tables and diffs:** the header row sticks inside its own scroll region, and on an impact range page it carries the from and to generation pair (a diff names it in each hunk header). Below 640 only the unit bar sticks.
  - **Truncated identities:** the full name, type and mechanism of an impact list's unit show on hover and keyboard focus once the text is cut off.
- Add an experimental, no-JavaScript reading walkthrough over Trail pins, with bounded published-source excerpts and explicit generation and evidence limits (WDS-157).

### Build

- Include deployment, threat-model and design-note documentation linked by the README in the gem. Clarify which Ruby/Rails combinations CI exercises.
- CI runs the Chromium browser, layout and accessibility specs in their own job on Ruby 3.4. They only ran on developer machines before.

### Changed

- Beta redesign of the shell, workspace and pages.
  - Shell: a 64px activity rail of grouped destinations (Explore, Understand, Change) with Guide, keyboard help and Display at its foot; one 44px top bar holding the breadcrumbs, the command search, a Files opener and a status chip that also carries the build-mismatch warning (the full-width banner is gone); on a phone, a 48px bar (Files, mark, current crumb, warning, search, Aa) and a bottom nav with a More disclosure. The Files sheet holds the file tree and the page's sections only.
  - Surfaces: the five Harness grounds (`--canvas`, `--surface`, `--raised`, `--stripe`, `--field`) in every theme, a 4px spacing scale, workspace and reading page modes, and hairline tables with no vertical gridlines and permanently underlined links.
  - Unit pages start with the source: a title and one linked facts line, a sticky tab row with the tab's controls docked beside it, and Details (the facts tiles, at `#relations`) and Outline as closed disclosures. Line 1 of the code sits within 220px on desktop and 250px on a phone. Phones get a Rails notes disclosure. On the Code tab, Open in editor is the primary action once an editor is set; Definition L1 sits in the tab row.
  - Home leads with the indexed unit count, one search, three start cards, the hubs and the types, with the status folded. Units is one table grouped by type with sticky group heads, a type rail and phone pills. Impact's range overview opens on a coverage note, four counts and a "Needs review first" queue. The choosers read as one column with a short caption and "How this works".
  - Copy: design and ticket codes and raw report values no longer appear in rendered text; the file tree shows whole file names, a bare unit count, and an unresolved chip only when there are some.
- Center the no-index and sign-in pages within the available content area while preserving readable text and scrolling in short windows.
- The Code tab gives source the room it needs and says where it came from. A unit with no notes drops the empty notes lane, a wrapped view narrows the lane to 240px below 960px so the source keeps its width, and the narrow-screen gutters stay aligned when the lane is dropped. The as-written caption now says the source is what extraction read from the working tree, not necessarily a commit.
- The Code tab's count says what it counts: `25 loc`, Woods' lines of code (neither blank nor a comment), where it said `25 lines` beside a code header of `37 lines` for the same file. The header now names both, `37 lines · 25 loc`, the loc explained on hover and focus.
- Dependents counts say what they count. The impact page's focus row counts the distinct typed units with an edge to the unit in this generation's graph ("6 typed units"). The hub notes, wherever they appear, carry graph_analysis' own per-identifier count ("hub, 19 dependents by identifier"). The two used to sit side by side with no label and read as a contradiction.
- The graph has one layout, the butterfly (D-30, closes woods-map#63). Radial and the clusters layout are removed from the Graph tab and `/woods/graph`; domain clusters stay on Landscape Domains and Components, whose rows now open the hub's depth-2 graph. No layout library is vendored.
  - **Labels:** the edges between the same two units share one path and one label (`has_many ×2`, `belongs_to, has_many`, `code_reference +1`), where the labels used to stack into each other.
  - **Bundles:** each edge turns at a trunk just outside its busier end's column, so a hub's edges bundle into one trunk instead of every edge in a gap sharing the midpoint. Overview mode draws the same routes.
  - **Focus:** this unit stands alone in the middle of its column, filled with the selection hue, and the fit centres it.
  - **Lanes:** wrapped columns stagger their lanes by half a row, so edges pass between units.
  - **Overview:** starts whenever the fitted zoom is below 0.5, where names cannot be drawn, as well as above 120 units or 150 edges.
  - Dragged positions saved under the old per-layout keys are not restored.
- The Graph neighbourhood, the Schema ER and the Lifecycle sequence draw their Mermaid from Woods' own builders (`Woods::Diagrams`, woods#826) when the loaded Woods has them. The Index MCP server's `diagram` tool and `woods:diagram` answer from the same builders. The text is unchanged, byte for byte: `spec/woods_map/woods_diagrams_spec.rb` compares every unit, depth, direction, filter and event on the fixture and the 300-model index. A Woods without the builders keeps the map's own. An edge without a mechanism draws a plain arrow in both, never an empty label. The lanes and flowchart views, `?since=` marks, C4 views, the ERD, History and the Trail stay in the map.
- The Graph tab never shows unnamed boxes.
  - **First view:** centred on the focus unit at a zoom where names render. The minimum zoom is that readable zoom, so the reader pans to the rest of the neighbourhood.
  - **Controls:** zoom in and zoom out buttons and the `+` and `-` keys, plus a link to the typed relationship list. The butterfly layout, bounded traversal and cached positions are unchanged.
  - **Large neighbourhoods:** past 120 units or 150 edges edges stay plain until one is lit, so the first frame stays inside its budget.
- Separated direct Impact warnings and tests from key-unit-mediated and transitive
  results in collapsible sections, highlighted untested focus units, reconciled
  Impact totals in the rail, formatted affected routes as structured lists, and
  linked `where` cells on the Unknowns tab.
- Navigation and the files sheet at any size of index and any width.
  - **The file tree is no longer in every page.** The sheet fetches it the first time it opens, one response per generation that the browser keeps. On a generated index of 4,500 units the status page went from 1.75 MB to 11.5 KB.
  - The tree leaves out framework and gem source files.
  - Folded folders hide what is under them; clearing the filter puts the folds back; an empty filter result says so in a live region.
  - **The sheet:** ☰ opens it at every width. Its header and filter stay in view while the rest scrolls. Below 960 it carries the primary nav, which the bar hides there.
  - **Below 640** the bar keeps a usable search field, and the status bar wraps instead of clipping.
  - **The trail** keeps one entry per unit, across its tabs. It never shows an empty entry, names pages from their title, and writes an action as `Controller#action` with one `#`.
  - **The peek** stays inside the code region, and Escape or ✕ returns focus to the reference that opened it.
  - **Keys:** `j` / `k` step into the page's first table from anywhere, and Shift+Slash opens the keyboard help.
  - **Expand all** reads *collapse all* while every row is open.
  - **Labels:** a toggle column names only what its rows carry.
  - **The lens:** `?lens=` renders that lens at that URL and remembers it, instead of redirecting to the bare URL; an unknown lens is ignored.
  - **Passage:** the rail links to the filter matrix and the callback ladder. The matrix can narrow to the filters that run on the page's action.
  - **Timeline:** below 640, the lane names are truncated so every dot is on screen.
  - **Hotspots:** quadrant points are named by their rank in the table, with units at one position sharing a point, so labels no longer collide.
  - **Landscape Status:** its state column fits *published*.
- Pages say what their evidence covers.
  - **Schema:** the rail jumps to Columns and Database facts. The writers column is headed "recorded callback writers", an empty cell says no callback writer is recorded (or that the unit publishes no callbacks), and a note says writes from jobs, services and plain methods are not indexed there.
  - **Unit pages:** a candidate list whose types all come from one file reads "N indexed types" and keeps each link, with the cannot-tell wording kept for candidates at different paths. The job facts row is "enqueued jobs" and says mail deliveries are not counted. An added or removed unit's `?since=` banner no longer says its source lines did not move. The callers panel counts references, and a site with no method is a "class reference".
  - **Landscape and Impact:** Domains opens with visible copy that the clusters are inferred relationship groups, not declared ownership, and shows the namespace each is named for. The Impact sidebar lists direct dependents and the total reached within the depth, and an empty Unknown tab says it covers what the index reported within the depth.
- Passage filters follow Woods' resolved chain (W-8, woods#800; B-16, woods-map#3). The filter matrix is drawn in chain order with each filter's owner, linked when the index holds it and marked `←` for a concern, and the filter stages count the filters that apply and list the skipped ones. A filter with an `if`/`unless` condition is marked conditional: Woods does not evaluate the condition, so its ✓ means it can run. On a generation extracted before W-8 the page keeps the declared `only`/`except` scopes and names the resolved chain as a limit.
- The reading trail keeps each page's full address, path and query, so returning through it restores the investigation (entry, pins, hops, generation, lens, range) instead of the bare page. The address never includes a `token`. Entries stored as a bare path by an earlier version still draw.
- The Schema tab and the ERD say what the evidence means.
  - **Defaults:** a column whose index publishes only that a default exists says "exists, value not published" instead of "yes". A published value is shown as published, and an empty string, `false` and no default read differently.
  - **ER scope:** the model Schema diagram is labelled "model associations only", counts the distinct tables it draws, and links to the ERD for the database's foreign keys.
  - **Incoming keys:** a has_many or has_one shows the foreign key its table publishes to this one. Otherwise it says "unchecked" and why, instead of a dash.
  - **Delete behaviour:** the finding beside a Rails `dependent:` option says the database delete action is not published.
  - **ERD totals:** the graph analysis's typed table names (`table:x`) are resolved to the published table before the unmodelled count, so a table counts once. A name no published table answers to is listed as its own finding and stays out of the counts.
- Upgraded Search with multi-word tokenized ranking (preserving Woods 2.2 order),
  full pagination past 50 results, type filter pills on narrow screens, optional
  namespace grouping, header submit button, and combobox ARIA fixes.
- Use Inter as the default reading typeface for UI prose while reserving Fira Code for code, identifiers, paths, counts, numbers and file trees, with calmer table link hierarchy and bounded prose line width.
- Upgrade `/woods` into a codebase entry page with direct search, view jumps, clickable unit-type counts and top connected hubs above the index and host status details.
- Surface changed method names (linked to `#L<line>` with `?since=`) on the Impact Changed tab using published `metadata.methods` extents, and add a Key signals summary strip (including risk breakdown by kind) at the top of Impact Overview.

### Dependencies

- Pinned Woods Map `0.1.0` to the Woods `2.2` minor release line (`>= 2.2.0`,
  `< 2.3.0.a`), excluding `2.3.0.alpha` prereleases.

### Documentation

- Design study, decision log and milestone plan under `docs/design/`.
- M8 (woods-map#10): `docs/THREAT_MODEL.md` (assets, actors, threats and the control for each, residual risks, a checklist for the host's own model) and `docs/DEPLOYMENT.md` (who may connect, tokens, `config.authorize` with Devise and an SSO header, origins, reverse proxies, the Content-Security-Policy and a host policy, rate limits, streaming behind proxies), beside Woods' `MCP_HTTP_TRANSPORT.md`.

### Fixed

- Method line links, concern method links and caller marginalia skip conditional and block `candidate` entries in `metadata.methods` so definite definitions win; the Code outline labels candidate entries explicitly (`woods-map#196`).
- Style the Units page left-rail type links on their own rows with right-aligned counts (`woods-map#181`).
- Turn edge-tile `+N more` overflow into an inline disclosure with links to every remaining unit, and clarify the `Depends on` eyebrow when a target appears in more than one named relationship row (`woods-map#180`).
- Fix four testbed page defects (`woods-map#182`): keep the History unit picker grid inside its container without mid-word breaks; order Landscape Domains mindmap members by unit type and weight ahead of routes; paginate whole-database ERD schema findings and support `?focus=<table>` (linked from model Schema pages); group Impact range risks by kind ahead of cycles and fold repeated cycle rows per unit.
- Link Passage database writes only to explicit model operations in the published action flow; keep other lifecycle selections as related exploration.
- An action whose name implies no model event (a `show`, an `edit`, a custom action) no longer draws a model save in its Across containers view or its `.mmd`. The map used to fall back to the model's first lifecycle chain, so an unrelated action showed a save and an INSERT it was never said to make. That lifecycle now appears below as a "Related lifecycle", labelled as not a step of the action. `create`, `update` and `destroy` still draw their save.
- Impact Flows and Trail mark ambiguous calls and show their published candidates without choosing a target. Candidate links require exactly one typed identity in the pinned generation.
- Keep the code activity strip thin on narrow screens instead of filling the wider gutter.
- Fixed Code tab concern marginalia lexical resolution and inlined concern
  reference links, collapsed duplicate same-target spans, tightened wrapped link
  targets and expandable `+N more` disclosures, hardened mobile Files sheet
  abort/timeout and folded row visibility, and aligned pre-existing Puma/Chromium
  CI specs and table column widths.
- Correct typed graph lookups for the published flat variants array: unknown constants remain unresolved and typed search results retain their own file paths.
- Correctness fixes across the unit and impact pages.
  - **Unknown action:** a Passage or Lifecycle URL naming an action the unit does not have answers 404 with the unit's actions as links (plain text on `.mmd`), instead of silently showing the first action.
  - **Impact by commit:** a SHA several retained generations recorded resolves (Woods: the commit's first capture as `from`, its last as `to`). A range whose endpoints are one generation says *Nothing changed*, and Woods no longer reads every unit to say so.
  - **Impact at scale:** the range's Changed and Affected lists render pages of 200 and 300 with previous and next links, opening on the page that holds a focused unit; the per-change *reaches* lookup is indexed once.
  - **Pre-change impact:** affected units are ordered nearest first, then by PageRank weight, so units nothing depends on (documentation that mentions the focus) no longer lead. Tests, the job rule and the Unknown tab now cover every unit within the depth, and unresolvable routes and volatile dependencies only the ones that name a unit in the radius, so the lens counts move with the depth. Each tab's tooltip says its scope.
  - **Diagrams over budget:** the Mermaid text folds under a *Mermaid text* disclosure instead of filling the page, and the `.mmd` link (which answers 422 above the budget) is left out while the copy stays.
  - **Graph Mermaid:** each unit is declared once, and the `focus` class the text applies is declared too.
  - **Routes tab:** the tab, the section header and the table count the same routes, including route units the controller's metadata omits.
  - **History tile:** churn says its window (`in 365d`); people counts the authors of the window from the commit table, or says *top N contributors* when only Woods' per-file list is available.
  - The graph page no longer calls itself full-screen: it keeps the bar and crumbs, with the canvas filling the viewport below them.
- The "Depends on" tile on a unit page no longer leaves dependencies off.
  - When a unit has more relationships than the tile's five rows, the last row collects the rest as "other".
    Before, relationships after the fifth were dropped.
    Which ones were dropped depended on the order the edges were published in.
  - The largest relationships keep a row of their own.
    Rows read in one fixed order, associations first.
- Remove the redundant breadcrumb files-sheet button; Files and sections remains available in the bar at every width.
- The "Used by" and "Depends on" tiles rank their groups by distinct units, the count each row shows.
  Before, a unit that reached the page by several edges counted once per edge.
  A row of four units could sit above a row of eight, and a larger group could fall into "other".
  The "other" row of "Depends on" no longer repeats a target that a named row links.
  It is omitted when that leaves it empty.
- End-to-end fixes from a mounted sweep of every page on the rails-8.0 and rails-7.2 testbed variants. Unit and file pages whose identifier or path ends in a registered extension (`config/database.yml`, `en.yml`, a `.json` or `.js` file) render HTML for a browser, curl and crawlers alike: Rails took the format from the extension despite `format: false`, answering 500 or a page without its layout. The root route (`GET /`) and any identifier ending in `/` open. Facts tiles link a dependency only when the generation holds that typed unit (woods#809). The file page lays its sections out in the page body. Without JavaScript the bar keeps its nav and search below 960. Self edges draw as loops on the graph canvas. The current tab is scrolled into view at phone width. The guidelines' sample bars no longer repeat the palette's id. Specs run again on the railties 6.0 floor.
- Reserve readable column widths in ERD and Impact tables and let long table,
  model and unit names scroll with keyboard or touch instead of clipping them.
- Scroll oversized summary fact values horizontally instead of splitting class-name segments.
- Give explanation controls native button semantics, name Mermaid source regions, correct the Schema section label, and keep narrow page tabs reachable through contained keyboard-accessible scrolling. Use native scrollbars without fades that obscure text at scroll edges.
- Keep History timeline date labels readable as the plot narrows, retaining endpoint dates and suppressing colliding interior ticks after font loading and resizing (WDS-150).
- List documentation separately from recorded dependents in Impact and Used by. Exclude it from Impact headline counts by default, offer a count-docs control, and omit test coverage claims on documentation rows.
- An `include` line's note in the code view says "inlined below" again for a namespaced concern once the index records concerns by full name (Woods' fix for lost-in-the/woods#955). The note compared only the last segment of the written constant, so every namespaced include would have read "not in the index". It now matches the written name against the full name, and an include written relative to its namespace against the full name it ends. A rooted include (`include ::Canopy::MoneyColumns`) gets a note for the first time, and matches only that exact full name. An index written before that Woods change records short names; there, a namespaced include reads "not in the index" until the index is rebuilt with `woods:extract`.
- Warn when a published index was written by another Woods build, and explain failed payload reads with a re-extraction panel instead of a server error. Show the published branch and build comparison in status.
- Keep the Graph tab focus, variant edges, two-hop traversal, deduplication, links and Mermaid node identities typed. Type filters follow the newly reached endpoint; reverse relationships retain their published destination type.
- Keep source gutters visible during horizontal scrolling; dismiss the search palette when focus leaves or Escape is pressed, reopen it on typing, ArrowDown or input click, and expose only actual choices as listbox options.
- Layout, History and Hotspots reading fixes.
  - **History picker:** a long path or namespace wraps inside its checkbox label, and the type and count keep their own cells.
  - **History:** a commit's detail lists the unit's own files first, then a few others, with a count that opens the rest in place. A commit touching twelve or more files is labelled broad. When every commit shown falls in a shorter range, the tab and the timeline offer "zoom to the last 30d".
  - **Detail toggles:** the expand control answers a click in a 24px square (44px on coarse pointers).
  - **Hotspots:** a line above the charts names the first structural risks, links each unit and jumps to the Structural risk table.
  - **Files:** a file with one typed owner and no unresolved membership has an "Open <unit> source" action; other files keep the chooser alone.
  - **Unit summary:** at 960px and wider the tiles share the row instead of leaving empty columns, and a name wraps after `::` or `/` before it wraps inside a word.
  - **Pin notes:** a note box grows with its text, opens taller on focus, and its column is wider.
  - **Pinned graph:** both units of a small graph sit inside the canvas on the first view and after "fit". The fitted pan centred the first unit even when the extent filled the room exactly.
- Link only published, typed-registry-verified constant spans; legacy source without span metadata stays highlighted but unlinked. Correct source-map run lengths so annotated source keeps the original file gutters.
- Links back to the current page keep an identifier's trailing slash. On the pages of the root route (`GET /`) the author filters, the Share URL, the `?since=` clear link, the token exchange and a refused `.mmd`'s page link were built from Rails' normalized path and led to 404s. Found by the final sweep on rails-6.0.
- Reduce repeated horizontal margins around mobile content panels and their nested sections, leaving more room for ERD, Impact and Code while preserving scrolling and control sizes.
- The page keys controller mounts once, on the body. The Passage tab and both impact pages mounted it a second time on their body element, so every page key ran its handler twice (`y` wrote once only because the first handler marked the key handled). Regression specs cover the single mount, `on:`-scoped callbacks listed under their own event only, and the existing path-extension, palette and copy-key fixes.
- Keep route files in the palette’s units group with their actual type and link; list only route units in the routes group.
- Keep Passage filter matrix action headings readable within padded columns, including followers and following, while retaining fixed layout and horizontal scrolling (WDS-144, D-17).
- Keep the Passage lifecycle section in view when switching events, including keyboard navigation, reload and Back, while preserving action and export context (WDS-145).
- Preserve incomplete Passage and Impact coverage: omitted action facts, missing templates or ivar metadata, and depth-limited partial chains stay unknown while available findings remain visible. Shared-partial focus follows render callers to their owners.
- Show the published draw file and line on controller Routes tabs, correct Callers help for mixin reference tags, and highlight TypeScript, TSX, JSX, JavaScript modules and Markdown with their own lexers. Route locations wrap so their full path and line remain readable.
- Resolve file-tree, palette, path-search and source-line links by the typed unit recorded at each file, including additional source paths; keep cached file trees separate across indexes.
- Scroll regions (wide tables, the filter matrix, the code view, Mermaid source, the history timeline) are keyboard-focusable named regions in the server-rendered HTML, so pages pass axe `scrollable-region-focusable` at 390 with JavaScript disabled; the cliff controller still drops the tab stop where nothing overflows. Found by the click-only walk of both design-study scenarios on testbed rails-8.0 and rails-6.0 (the M1 exit criterion).
- Search and freshness fixes.
  - **Code search** asks Woods to read up to every unit of the generation (`max_scan:`, when this Woods accepts it) instead of stopping at the MCP scan budget. An incomplete search now says why it stopped and how much it read, for example "stopped after reading 500 of 8000 units' source (scan budget)". It no longer claims to have searched every unit, the empty state no longer suggests code search from code search, and the info tip names the stop reasons it promises.
  - **Name search** puts the exact name first, then exact short names (the last `::` segment, a table's name, a route's path), then prefixes, then other matches. It merges literal prefix, short-name, table and route searches so a broad query cannot push the exact name or its table off the page, in the same order on every generation.
  - **Path search** names the units that own each file.
  - **Freshness** runs Woods' quick check once per index and generation for 30 seconds instead of on every request. The bar says "no drift seen" when Woods' new coverage shows no drift in what it read, and links to a freshness row on the status page with the coverage, Woods' reasons and next steps in plain words.
- Keep highlighted Code gutters opaque so horizontally scrolled source does not paint over line numbers and activity ink.
- Count the distinct tables drawn by Woods in table-unit Schema diagrams.
- Long table values now show “↔ Scroll value” while they overflow, distinguishing their native scroll area from the surrounding table (WDS-149). The conditional cue remains visible before JavaScript measures the value, and accessible scrolling instructions are removed when it fits.
- The token sign-in field stays visible below 640px. It was styled as the file tree, which the responsive rules hide on a narrow screen, so a phone reader could not enter the token. It now has its own styling, unchanged at desktop widths.
- The "Used by" tile on a unit page no longer leaves dependents off.
  - When a unit has more dependent types than the tile has rows, the last row collects the rest as "other".
    Before, those types were dropped, and which ones depended on the order the edges were published in.
  - Types of equal size now order by the Landscape's type order, then by name.

### Performance

- Graph canvas performance:
  - Above 120 units or 150 edges, the first draw skips labels, arrows and edge routing until the reader zooms in.
  - Cytoscape warms on a small off-screen graph while the neighbourhood request is in flight.
  - On the 300-unit, 1,000-edge benchmark, the first draw drops from a median of 853 ms (min 693) to a median of 366 ms (min 318) at load average 4.4.
- A hub's first impact view no longer opens every unit it reaches.
  - **Render-by-name unknowns:** the Unknown tab opens only the reached units that Woods' graph lists as having unresolved renders (`unresolved_render_count`, woods#837), through `Repository#units_with`. A generation from an older Woods, or a Woods without the summary, still opens every reached unit.
  - **Action templates:** the passages behind the unassigned-ivar rule find an action's templates through an index of the generation's view templates, built once per template list, instead of scanning every template for every action.
- Pages stay usable on a large generation (measured on synthetic apps of about 4,600 and 10,300 units).
  - **One reader per generation:** the index reader, the dependency graph and what the map derives from them (the typed node lookup, file ownership, the identifier index, the unit listings) are built once per published generation and shared by the requests that pin it (`WoodsMap::GenerationSnapshot`), where every request re-parsed the graph and re-read every unit index. Derived values are frozen.
  - **Units index:** each type shows its first 100 units, by name, with its exact count and a link to `/woods/units?type=<type>`, which lists that type 500 a page.
  - **Long lists page:** a graph's list equivalent (300 edges a page) and an impact's affected units (300 a page) carry a pager that keeps the page's query. The affected list looks up its covering tests once instead of once per row.
  - **Mermaid text over 64 KB is not carried in the page:** a diagram over its drawing budget says its text is not carried and offers no copy (its `.mmd` answers 422 with the reason, as before); an unbudgeted one, such as the blast radius, copies from its `.mmd` route, from the panel and the Share menu. A hub's depth-2 neighbourhood or blast radius no longer carries megabytes of text, three times over. The full-screen graph links its `.mmd` like the Graph tab.
  - **Commit table and graph text:** the generation's commit table is parsed once per generation instead of on every Code, Graph and History page, and a neighbourhood builds its Mermaid text and node ids once per request (a hub's depth-2 graph built them twice).
  - **Impact rules and unknowns:** the unassigned-ivar rule's outcome and the "render by name" unknowns are kept per generation and reach (`GenerationMemo`); at a hub they read a passage for every reached action and nearly every unit of the generation.
- A retained range is compared once per process, with Woods' `ReportCache` (woods#835) when the installed Woods has one. The impact page's lenses and pages, the unit diff and `?since=` views of one range share one comparison. Woods keys it on the payloads the range resolves to, so `gen:N`, a commit SHA and `now` naming one pair share it, and a new publish or prune is a new key. On a Woods without the cache, each view still compares.

### Security

- M8 staging hardening, first slice (woods-map#10). Every engine response carries the engine's own Content-Security-Policy: scripts, styles and fonts load only from the digested assets route, inline scripts only with a per-response nonce, no `'unsafe-inline'` or `'unsafe-eval'`, `frame-ancestors 'none'`, `base-uri 'none'`, `form-action 'self'`, `connect-src 'self'`. Host pages outside the mount are untouched; `config.content_security_policy` amends the policy or hands the header back to the host. Views no longer write `style` attributes (classes in `map.css`), and Pele's SVG styles are applied through the CSSOM. Search with the palette, the graph JSON and impact have a per-client in-process budget (`config.rate_limit`, `rate_limit_period`, `rate_limit_key`; 120 per minute by default) answered with a 429 panel or JSON and `Retry-After`. Writes check Origin, then Referer, then Sec-Fetch-Site; the token-less loopback mode also requires a loopback Host (DNS rebinding) unless the name is in `config.allowed_origins`. `WOODS_MAP_RUN_HTTP_SERVER=1` runs the gate end to end under Puma.

### Upgrade Notes

- Re-extract after upgrading Woods. Some units have new types in Woods 2.2; cross-generation comparisons can show a deletion and an addition, and saved typed Trail URLs for an older generation may need to be recreated.
