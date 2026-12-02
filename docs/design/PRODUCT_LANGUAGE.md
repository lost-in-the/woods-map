# Product language standard

Every string Woods Map renders follows this standard. It applies
[ASD-STE100 Simplified Technical English](https://www.asd-ste100.org/) (STE)
and cognitive-access rules for readers with ADHD or anomic aphasia: low
working-memory load, no word-finding traps, and fast scanning under fatigue.

The vocabulary lives in code, in `WoodsMap::CopyHelper`
(`app/helpers/woods_map/copy_helper.rb`). The rendered-copy guard is
`spec/requests/product_language_spec.rb`. Change both when this page changes.

## Why

The index is honest and detailed. The first copy was compressed and
academic. It worked for a reader who already held the whole model, and it
failed a tired reader. Five failure modes caused most of the load:

| Failure mode | Why it breaks reading | Fix |
|---|---|---|
| Omitted `that` and `which` | The reader re-parses at the second verb | Keep relative pronouns and articles |
| Double negatives and hedges | Each negation costs a memory slot | State what is true |
| Synonym drift | The reader must match `snapshot`, `generation` and `payload` | One term per concept |
| Metaphors and storage names | Each click needs a translation step | Rails words a developer knows |
| Answers buried behind semicolons | The fix comes after three caveats | Answer first, then reason, then action |

## The ten rules

1. **One word, one part of speech, one meaning.** Never rotate synonyms. See the part-of-speech lock below.
2. **Noun clusters of three words or fewer.** Break longer stacks with `of`, `for` or `in`.
3. **Keep articles and `that` / `which`.** Write "Woods does not record which locals a partial reads", not "no local a partial reads".
4. **Active voice and simple tenses.** "Woods did not check flows", never "Flows were not checked". Use verbs, not nominalizations (`compare`, not `make a comparison`).
5. **Short sentences.** Labels and leads: 16 words or fewer. Explanations: 20 words or fewer. One instruction per sentence. No semicolons in UI prose. Two sentences per UI paragraph at most.
6. **State what is true.** No double negatives ("not a conclusive zero") and no vague hedges. Use "If [condition], [result]."
7. **Answer first, reason second, action third.** Warnings, refusals, banners and empty states follow this order.
8. **Concrete Rails names.** Model, controller, action, view, partial, job, mailer, table, column, route, file, line, test, commit, snapshot. Never storage internals (`retained payload`, `PublishedIndex`, `witness path`, `ivar`, ticket codes, raw enums).
9. **Colour never stands alone.** A status pairs a colour with a geometric icon and a one-to-three-word label (`Partial coverage`, `Build differs`).
10. **Quiet honesty.** State a static-analysis limit once per page, in "About this data" or the rail's limits. Omit normal zero counts.

## Vocabulary

### Core terms

| Concept | Say | Never say |
|---|---|---|
| An indexed class, template, route, table or job | **Unit**, or its type when known: model, controller, table, job, view | record, subject, focus, node, item |
| A saved point-in-time index | **Snapshot** paired with its Git commit SHA (badge: `gen 2 · f100000`). Snapshot numbers are local to each machine or worktree; the commit SHA tells you whether two checkouts indexed the same code. | generation (in prose), Index v1, retained payload, payload, endpoint |
| The two sides of a comparison | **Before** and **After**, or Snapshot 1 and Snapshot 2 | From and To payloads |
| Units that rely on this one | **Used by** | incoming edges, reverse dependents |
| Units this one relies on | **Uses**, or depends on | outgoing edges |
| A path from one unit to another | **Dependency path** | witness path, expanded membership |
| A detected problem | **Warning** | flag, finding and risk rotated on one screen |
| Evidence that is missing | **Missing data**, **Not checked** | unknown record, not a conclusive zero, `not_computed` |
| A Ruby instance variable | **`@variable`**, instance variable | ivar |
| Something the index lacks | **Not indexed** | not in the index, unpublished |
| A unit that many units use | **Key unit** (plural: **Key units**) | hub, widely used, high fan-in |
| What a change to a unit reaches | **Change reach** | blast radius |
| The database tables and their keys | **Schema** (the page at `/woods/erd`) | ERD |
| Tables drawn together on the Schema page | **Group**; a table with no namespace is **Ungrouped** | chunk, (no namespace) |
| One controller action from request to response | **Request flow** (the tab at `/passage`) | Passage |
| Steps placed in the processes that run them | **Container flow** | C4 dynamic |

### Landscape tabs

URL paths stay stable (`/landscape/components`, `/landscape/containers`, `/landscape/context`, `/landscape/status`) while visible tabs use plain Rails names instead of C4 level names:

| Tab | URL path | What it shows | Never say |
|---|---|---|---|
| **Structure** | `/woods/landscape/components` | Application code grouped by package, namespace (with views grouped under Views), or domain cluster | Components (as a C4 tab title) |
| **Hotspots** | `/woods/landscape/hotspots` | High-churn key units, layer coupling, and structural risks | — |
| **Domains** | `/woods/landscape/domains` | Inferred relationship clusters seeded from namespaces (mindmap + table) | — |
| **Runtime** | `/woods/landscape/containers` | Web and job processes, databases, and caches | Containers (clashes with Docker) |
| **Integrations** | `/woods/landscape/context` | External services, mail delivery, object storage, and declared consumers | Context (C4 jargon) |
| **Index data** | `/woods/landscape/status` | Which index facts this snapshot publishes | Status (clashes with Home), Coverage (clashes with test coverage) |

### Why Snapshot instead of Index v1 or Generation

Each Woods output directory increments its own local sequence number (`gen 1`, `gen 2`) every time you run extraction on that machine or Git worktree. Calling it `Index v1` falsely implies a shared team-wide version; calling it `History` collides with the Git commit timeline. Using **Snapshot** in prose and pairing the local number with the short Git commit SHA (`gen 2 · f100000`) makes it obvious across multiple machines and worktrees when two developers are viewing the same commit despite different local snapshot counts.

### Page subtitles

| Page | Subtitle |
|---|---|
| Home | Search code and check index status |
| Impact | Check what a change affects |
| Graph | See what connects to a unit |
| History | Recent commits and files that change together |
| Trail | Follow code across jobs and mailers |

### Code view controls

| Before | Now |
|---|---|
| `lens: as written \| effective class` | `View: File only \| With concerns` (phone: `File \| +Concerns`) |
| Open in the Trail | Trace from here |
| copy for PR comment | Copy PR comment |
| copy focus URL | Copy link |

### Part-of-speech lock

| Word | Role | Use instead for the other role |
|---|---|---|
| filter | noun (a before-filter) | verb: narrow, show only |
| change | noun (5 changes) | verb: modify, update |
| check | verb (Check freshness) | noun: status, result |
| match | noun (3 matches) | verb: find, fit |
| pin | verb (Pin snapshot) | noun: pinned snapshot |
| focus | noun | verb: select |
| trace | verb (Trace from here) | noun: flow, trail |
| diff | noun (View diff) | verb: compare |
| index | noun (the Woods index) | verb: extract |
| flag | retired | noun: warning; verb: mark |

## Message patterns

1. **Page intro:** `[Verb] [object] to [outcome].` 15 words or fewer. Example: "Pick a unit to see what depends on it."
2. **Warning (alert row):** a title naming the symbol and the problem (12 words or fewer), one line of impact (16 words or fewer), then one or two verb actions (`Open L14`, `View diff`).
3. **Missing data:** `[Count or state]. [What is missing]. [Where to look].` Example: "0 flows recorded. Coverage: not checked. Flows can still exist. See what was skipped."
4. **Refusal:** a plain headline, one sentence of cause, then the fix steps as a list.
5. **Freshness:** `up to date`, `files changed since snapshot`, `snapshot is outdated`, `freshness not checked`.

## Enforcement

- `CopyHelper` owns the words for coverage values, missing-data reasons, warning kinds and their reasons, freshness states and unit type labels. Views never call `.tr('_', ' ')` on a known report enum.
- Empty states keep a short title, a one-sentence `lead`, and a folded "How this works" for background.
- Warnings use the alert row: chip and title, impact, actions. Never three sentences in one bold run.
- CLI commands, rake tasks and identifiers sit in `<code>`, never in Markdown backticks.
- `spec/requests/product_language_spec.rb` renders the main pages, every Impact comparison tab, a Request flow with warnings and the refusal page. It fails on ticket codes, raw enums, storage internals, backticks, banned phrases and `ivar`, on semicolons in alert rows, leads and banners, and on alert titles over 16 words or leads over 22.
