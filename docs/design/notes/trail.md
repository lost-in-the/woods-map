# Trail

Scope: M6, [woods-map#8](https://github.com/lost-in-the/woods-map/issues/8),
requirements C-1 to C-5 (design study, section 5). No board draws the Trail
([coverage.md](../coverage.md)); this note is its contract. It composes the
existing partials and the B6-Lifecycle and B6-Graph visual language.

The Trail is the page you reach once you know your entry point. It answers
"what happens, in which process, when this runs, and what is wrong with it",
across async hops, from facts the generation already publishes. The exit
criterion is design-study scenario 2 (the failing mailing-list job),
reproducible end to end from one URL.

## Route and URL state (C-3)

`GET /woods/trail` with no parameters is the entry chooser. Every other
state is in the query string, and the query carries identifiers and
generation numbers only. It never carries a token, a file path or free text:

| Parameter | Value | Default |
|---|---|---|
| `entry` | a flow entry: `Job#perform`, `Mailer#action`, `Controller#action`, `Model@create`, `Model@update`, `Model@destroy`, `Model@after_commit(create)` (the W-5 grammar), or a bare job or mailer identifier, read as `#perform` or its only action | none: the chooser |
| `pin[]` (repeated) | `type:identifier`, at most 24 | none |
| `gen` | the generation the board was made against | the published one |
| `hops` | the async hop budget, 1 to 3 | 2 |

- An `entry` whose unit is not in the generation is a 404 with the chooser.
- A malformed pin is dropped and named. A pin whose typed unit is not in the generation stays on the board as missing. A board survives a rename as evidence of what was there.
- `gen` reads that retained generation, through `Repository#with_generation`, so a board pasted into an incident thread shows what it showed when it was made. A banner says when it is not the published one and links the same board on the current generation. A generation that is no longer retained is named and the published one is read.
- The URL is not compressed. Identifiers stay readable in an issue, and a board of 24 pins stays short enough to paste.
- **Notes stay in the browser.** A note is free text and could hold anything. A URL lands in logs, chat previews and referrers. Each pin's note is kept in this browser's local storage under the board's key (entry, pins, generation), and the page says so. Without JavaScript there are no notes.
- **No server-side save.** C-3's optional `<index>/explorer/boards/` save is not built: the engine is read-only over the index (the read-only and gated non-negotiable). A saved board is its URL. The limit is listed on the page.

## Lifecycle builder (C-1)

`WoodsMap::LifecycleBuilder` assembles the entry with Woods' `FlowAssembler`, through `Repository#flow`. That is the same assembler `trace_flow` uses, over the pinned generation's graph and payload, which `Woods::MCP::IndexReader` resolves. The generation's precomputed document is used when it has one for the entry (controller actions, W-14); otherwise the flow is assembled on demand and cached per generation and entry, as the design study's storage section asks.

Woods follows both kinds of async hop. A `perform_later` continues into the job's `perform`. A mail delivery continues into the mailer action, which the operation names as `mailer_action`. The builder then:

1. **Numbers processes.** The entry runs in process 0. A step reached through an `:async` operation, or through a `_later` delivery, starts the next process. A step reached by a call stays in its caller's. The hop budget cuts later processes. A cut step is listed as "beyond the hop budget", never dropped silently.
2. **Runs the model event a controller action's save implies.** A controller step whose flow calls `save`, `create`, `update` or `destroy` adds the model event the Passage ladder reads from the action (`PostsController#create` → `Post@create`), in the same process, marked "save implies" ([entry-lifecycle.md](entry-lifecycle.md)).
3. **Follows the graph where the flow stops.** A unit of the flow can carry a published `job_enqueue` edge to a job the flow did not reach, for example an enqueue in a framework callback or behind a receiverless call. That job's `#perform` is assembled as a new process while the budget lasts, and the hop is marked "from the graph" because no flow operation shows the call site.
4. **Adds the mailer's templates.** A mailer step gains its action's templates (`Passage#templates`, the same resolution the Passage tab uses) as view steps in the same process.
5. **Assigns lanes by unit type.** The lanes are request (route, controller), model (model, model event, concern), service (every other application type), job, mailer and view (template, component), in that order. Lanes with no step are left out.

Receiverless calls and dynamic dispatch stay as the flow labels them. A callback the model does not define (a framework callback or a proc) is a counted limit, not a step. The lanes have gaps where the flow has gaps, and the page says how many.

## Flags (C-2)

`WoodsMap::TrailFlags` derives flags from published facts. Each flag names its evidence, and a flag whose fact is absent becomes a limit that names the W-item:

| Flag | Severity / chip | Evidence | Absent fact |
|---|---|---|---|
| no retry_on or discard_on | risk (`:warn` → `:failed` chip) | job `retry_on` and `discard_on` both empty, `resilience_source` runtime or static (W-4) | "job resilience facts need a newer Woods: re-extract with it" |
| enqueues inside transaction | risk (`:warn` → `:failed` chip) | non-`after_commit` model callback with `jobs_enqueued` | — |
| no rescue_from | warning (`:note` → `:warn` chip) | job `rescue_from` empty, under the same condition | as above |
| dynamic dispatch | warning (`:note` → `:warn` chip) | a flow `:dynamic_dispatch` operation, with its line | — |
| ambiguous call | warning (`:note` → `:warn` chip) | an ambiguous flow call with candidate targets | — |
| cross-database association | warning (`:note` → `:warn` chip) | a graph edge with `cross_database: true` from a step or pin | — |
| template reads an unassigned @variable | warning (`:note` → `:warn` chip) | `Passage#flags` for the mailer action (W-7, advisory) | "unassigned template @variables need per-action facts" |
| conditional callback | note (`NEUTRAL_RULES` → `:idle` chip) | a model-event callback with `if`/`unless` conditions | — |
| if without else | note (`NEUTRAL_RULES` → `:idle` chip) | a flow `:conditional` operation with no `else` branch, with its line | — |
| hub | note (`NEUTRAL_RULES` → `:idle` chip) | the unit is a hub in `graph_analysis.json` with at least `MIN_HUB_DEPENDENTS` (5) direct dependents (identifier scope, as everywhere) | analysis absent |

Flags sort by severity (risks first, then advisory warnings, then neutral informational notes in `NEUTRAL_RULES` so warning hues stay reserved for substantive issues). They are shown on their step, rolled up per pin, and listed in one table.

### Section ordering

When an entry lifecycle is present, the page leads with a compact risk-summary strip (`N risks`, `M warnings`, `K notes`, and a `View warnings ↓` jump link) followed by **Lanes**, then **Warnings**, **Steps**, the collapsed reading walkthrough (when pins exist), and **Pinboard** (matching the sidebar rail order). On a pins-only board (no `entry`), **Warnings** renders first.

## Pinboard

Each step has a pin toggle: a link to the same board with the pin added or removed. A field also takes a typed identity, and the entry's units can be pinned in one go. A pin card shows the unit link, its flags and its note. The board's key decides which notes it shows.

## Pinned views

- **Graph of pinned.** This reuses the M5 graph controller and its schema version 1 elements. `GET /woods/trail/graph` answers with the pinned units as nodes and the published edges between them, in the neighbourhood JSON shape. The page carries the same flowchart fallback and list equivalent.
- **ERD of pinned.** This reuses `ErdDiagram`. The tables of the pinned models and of the pinned `database_table` units form one synthetic chunk under the ER table budget (R-4).

## Co-change (C-5)

Co-change reads the pinned generation's commit table (W-3, `git_commits.json`, read through `Repository#git_commits`). It lists the commits that touched the files of two or more pinned units, newest first, with the pins each touched. A pin's files are its graph node's `file_path` and `source_paths`. A generation without a table says which state it is in (`commit_table_state`), as the History tab does.

## Export (C-4 under D-25)

The Share menu offers the board's focus URL and its Mermaid, nothing else:

| Diagram | URL |
|---|---|
| lanes, a `flowchart LR` with one subgraph per lane and dashed async edges | `/woods/trail.mmd?entry=…&pin[]=…&gen=…&hops=…` |
| graph of pinned | `/woods/trail.mmd?view=graph&pin[]=…&gen=…` |
| ERD of pinned | `/woods/trail.mmd?view=erd&pin[]=…&gen=…` |

These follow [mermaid-text-urls.md](mermaid-text-urls.md): the same answers, budgets as 422, and a bearer header or cookie, never a token in the URL. D-25 replaces C-4's Markdown export: there is no Markdown or JSON report. Unit links stay in the focus URL's page, not in the text.

## Handoff summary (woods-map#132, D-25 as amended)

A recipient of a scope-only link loses the sender's reasoning, and free text in a URL invites injected content and length limits. So the Pinboard section ends with a conclusion field, an open question field and a *Copy handoff summary* button (all needing JavaScript).

- **Built in the browser.** The `pinboard` controller joins the conclusion, each pin's note and the open question into Markdown. An empty conclusion or question is left out.
- **Cited units.** Each pin is a link to its unit page at the absolute, token-free address (`config.public_url` when set). A pin the generation lacks stays text. The first line names the generation and the board's `focus_url`.
- **Clipboard only.** A click is the consent. Nothing is stored beyond the notes already kept in this browser, nothing is fetched and no text enters a URL.
- **Share panel.** It says before copying that the link carries the page and its query and not the notes, conclusion or questions, and that a generation or hop count in it is applied again on opening.

## Limits named on the page

- Notes are per browser, and boards are not saved on the server (above).
- Flows are Woods' static flows. Receiverless calls, procs and dynamic dispatch are not resolved.
- Graph-only hops show no call site.
- Model events are assembled on demand. Woods precomputes flows for controller actions only.
- "Explain this investigation" is the guide's action on this page (M7, #9), offered when the guide is enabled; the guide's answers hand units back with *pin* and *open as investigation* ([M7 note](m7-guide.md)).

## Reading walkthrough spike (WDS-157)

The ordered pin list can also be read as a source-backed walkthrough. A
collapsed disclosure above the existing board contains an ordered stop list,
previous/next anchors and published source excerpts. It works without
JavaScript. This is a reading order selected by the reader, not a runtime
execution trace or an AI explanation. Notes remain in the existing pinboard.

Each stop retains its typed identity even if the generation no longer has the
unit. Excerpts come from the request's pinned repository and are limited to
20 lines / 4,000 characters each, at most 24 stops. Missing source is named;
there is no host source-file read. The current-unit link explicitly names its
current-generation behavior: unit pages do not implement historical source
navigation. This spike does not claim to repair that larger reader contract.

### Hosting options

The present engine already needs no Node, asset compilation or asset pipeline.
This spike adds no dependency, endpoint, index schema, JavaScript or stylesheet.
It adds at most 24 unit reads to a Trail request and at most 96,000 source
characters to the HTML before escaping. Collapsing the disclosure saves screen
space, not server work. Lazy loading is a useful follow-up if real measurements
show the request cost matters.

Keep the mounted engine for the first experiment: existing auth, generation
locks and published-index readers remain intact. An off-server-built static
snapshot could remove Ruby/Rails from the serving machine, but requires a
separate export and access-control contract, explicit stale-generation labels,
and a review of source disclosure. A minimal Rails reader host could avoid
booting the client application, but is outside the current engine-only contract
and needs measurements and a relocated-root freshness decision (WDS-131).
Neither deployment option is implemented or benchmarked here.

Adoption gate: compare completion time and wrong turns for the same cross-unit
reading task with ordinary pinboard navigation versus walkthrough stops. Keep
it if users can explain the selected evidence faster without mistaking reading
order for execution. Mounted testbed axe, screenshots and human acceptance are
separate from request specs and Chromium fixture checks.

## Encoding contract

- **Question:** What happens across synchronous calls and async job/mailer hops from one entry point, which warnings apply, and which pinned units belong to the investigation?
- **Invariants:** Explicit process numbering across async hops, hop-budget truncation listed (`beyond`), typed pin identities retained even across renames, and generation pinning in the URL.
- **Known blind spots:** Static flows omit receiverless calls, procs, and dynamic dispatch; graph-only hops have no call site; walkthrough reading order is user-chosen and not an execution trace; browser-local notes never travel in shared links.
- **Exact fallback:** Numbered Steps table with operation line links, Warnings table with named evidence, Pinboard, and Pinned Graph/Schema/Co-change tables.
- **Upgrade condition:** Structured span-tree Flow JSON + `<canopy-map>` interactive flow lanes with explicit transaction/process barrier cuts.
