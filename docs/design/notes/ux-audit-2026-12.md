# Woods Map UX, Accessibility, Page-Complexity & Visual-Hierarchy Audit (2026-12-01)

Independent read-only audits performed by three Codex GPT-6.2 Sol specialist agents against 30 Chromium interaction-state captures (`script/ui-audit-capture.py`) at `1440×960` (Dark, Light, High Contrast) and `390×844` mobile.

---

## 1. Page-by-Page Content & Complexity Map

| Page / Route | Primary user job | Key regions & data structures | Visible controls (1440px) | Load | Primary complexity hotspot |
|---|---|---|---:|---|---|
| **Home** (`/woods`) | Find a unit or pick a workflow | Headline, search + palette, 3 start cards, connected hubs list, type chips, folded index/host status | 52 | **Low** | Repeated `Graph`/`Impact` links per hub; build status in both top bar and status disclosure |
| **Units** (`/woods/units`) | Browse/filter typed units | Sticky type rail (or mobile pills), sticky table/group headers, grouped unit/file table | 66 all / 31 filtered | **Low** | Clean; mobile pill strip relies on swipe discovery |
| **Unit Code** (`/woods/units/:type/:id`) | Read source & callers | Workspace header/tabs, source lens, line/heat gutters, linked code, marginalia, callers table, Details & Share popovers | 85 | **Medium** | `Details` popover is dense; nearby jumps (`Code at L…`, `Outline`, `Callers`) have distinct scopes |
| **Unit Schema** (`/woods/units/:type/:id/schema`) | Inspect table, associations, constraints | Jump rail, ER diagram, Class diagram, Associations / Columns / Database facts tables | 38 | **Medium** | Two diagrams precede the concise Columns/Constraints tables |
| **Unit Routes** (`/woods/units/controller/:id/routes`) | Map HTTP routes to actions & helpers | Verbs/actions rail, declared routes, action sources, route-helper references | — | **Medium** | Action names repeat across rail and first two tables |
| **Unit Lifecycle** (`/woods/units/:type/:id/lifecycle`) | Follow execution order for an event | Event & diagram-format switchers, rail, Sequence/Flowchart/Lanes diagram, ordered steps, state machine transitions | 71 | **High** | Selected event, diagram format, and machine-wide transitions compete |
| **Unit Request flow** (`/woods/units/:type/:id/passage`) | Trace one action request → response & warnings | Action picker, 6-stage ladder + mirror rail, inline facts, warning cards, coverage notes, cross-action filter matrix, callback ladder | 69 | **High** | Mixes 3 scopes (selected action, all-actions matrix, model callback ladder); warning card sits below stage data |
| **Unit Graph** (`/woods/units/:type/:id/graph`) | Understand connections & blast reach | Workspace tabs, filter rail (`direction`, `depth`, `types`, `via`, `flows`), Cytoscape canvas + bottom-left `− \| Fit \| +` dock, optional static Mermaid panel, Timeline presets/sliders/commits, paged edge list | **146** (150 w/ Mermaid) | **Overloaded** | Competing representations (canvas + static diagram + edge list), multiple overlays, mobile filters hidden inside Files drawer |
| **Full Graph** (`/woods/graph?centre=…`) | Explore connections with Change reach toggle | Chooser (Low) or shared Graph explorer + Change reach highlight toggle + domain links | **138** | **Overloaded** | Same competing panels as Unit Graph |
| **Unit History** (`/woods/units/:type/:id/history`) | See commit history & snapshot diffs | Window/grouping switchers, commit strip, expandable commits, snapshot comparison diff | — | **High** | Commit dates, earliest retained gen, and snapshot-to-snapshot diffs are 3 different clocks |
| **Schema / ERD** (`/woods/erd`) | Inspect DB groups & FK integrity | Column/grouping switches, 4 global KPIs, group rail, chunk ERD, tables in group, cross-group links, global findings | 42 | **Medium** | Global KPIs/findings surround a single-group diagram; Mermaid copy repeated in title & diagram |
| **Impact Chooser** (`/woods/impact`) | Compare snapshots or check planned reach | Before/After compare card, planned-change focus form, hubs table | 41 | **Medium** | Two distinct jobs stacked; headings clarify the split |
| **Impact Range Diff** (`/woods/impact?from=…&to=…`) | Triage changes, risks & candidate tests | 7 lenses, left rail, 4 KPIs, review queue, candidate tests, changed/affected previews, coverage/provenance tables | **115** Overview / 66 Warnings | **Overloaded** | Overview (6,168px) repeats lenses/KPIs/rail; Warnings opens with 8 `Widely used` rows before substantive risks |
| **Landscape** (`/woods/landscape`) | Architectural overview & drill-down | 6 tabs (`Context`, `Containers`, `Components`, `Hotspots`, `Domains`, `Status`) | 48 | **Medium** | Container cards, diagram, and relationship table overlap; 6 lenses mix architecture levels and status |
| **History Chooser / Timeline** (`/woods/history`) | Compare co-changing units over time | Suggested units checklist (Low); multi-unit lane chart, pair table & commits (High) | 34 | **Low / High** | Shares "Timeline" name with Graph's commit-highlight brush |
| **Trail** (`/woods/trail?entry=…`) | Trace entry across async hops & hand off | Board rail, Warnings, Lanes table + diagram, Steps, Pinboard + local notes, Pinned Graph/Schema/Co-change, Limits | **89** | **Overloaded** | 8 sections mix reading a flow (Warnings + Lanes + Steps) with assembling a pinboard handoff |
| **Guidelines** (`/woods/guidelines`) | Component reference & state audit | Sticky index, tonal ladder, components, simulated interactive states matrix, mockups, engine boards | 330 | **High** (reference) | Expected for a full catalog; needs finer index anchors |

---

## 2. Top Defects Fixed Immediately (Same Pass)

1. **Mobile (`390px`) Graph toolbar clipping** *(flagged by all 3 audits)* — Re-applied `@container wm (max-width: 639px) { .wm .dia .dh .tools { margin-left: 0; flex: 1 1 100%; flex-shrink: 1; min-width: 0 } }` after the base toolbar rule and set `44px` coarse-pointer targets on `.dia-zoom button` and `.hud-reset`.
2. **Search combobox arrow scroll** *(Audit 1 P1)* — `palette_controller.js` now updates `aria-selected` in place and scrolls `.palette` smoothly to keep the active option visible without jumping the page.
3. **Files drawer modal background `inert`** *(Audit 1 P1)* — `sheet_controller.js` now marks `.skip-link`, `.app-shell`, and `.bottom-nav` as `inert` while the Files drawer is open so assistive technology cannot traverse behind the scrim.
4. **Focus restoration on HTTP clipboard fallback & `Reset layout`** *(Audit 1 P1)* — `copy_controller.js` restores `document.activeElement` after removing `.copy-staging`; `graph_controller.js` shifts focus to the zoom dock before hiding `Reset layout` and announces the reset.
5. **High Contrast `3px` focus ring & valid Guidelines ARIA** *(Audit 1 P2)* — Unified `--focus-w` (`2px` default, `3px` HC) across tabs, switches, and toolbars; changed static Guidelines tab specimen from `role="tablist"` to `role="group"`.
6. **Zero-risk hierarchy cues** *(Audit 3 "Now")* — Weighted `.units-table tr.grp-head .grp-name` to `600` and raised `.facts-line a` resting underline opacity from `45%` to `70%`.

---

## 3. Remaining Backlog Items (Tracked for Next Iteration)

### Usability & Complexity Simplifications (Audit 2)
1. **Mobile Graph local `Filters` trigger & Zoom floor feedback:** Add a visible `Filters` button directly on Graph below `960px` (rather than relying on the `Files` drawer) and show a clear limit message when `Fit` hits the `0.75` readable zoom floor; preserve `types[]` and `via[]` when switching `direction`/`depth`.
2. **Align Impact `Warnings` tab ordering with `Overview` triage:** Put substantive behavioral/schema risks ahead of `Widely used` rows, and move Overview's open provenance/parameter tables behind a single disclosure.
3. **Graph Timeline single selection state:** Update slider `From`/`To` dates dynamically as thumbs move, constrain endpoint order, and add a `Back to graph` jump link beside active highlights.
4. **Trail & Request flow progressive disclosure:** Lead Trail with numbered Steps + Pinboard (with Lanes as an alternate view) and place Request flow's actionable warning summary right beneath the action picker.

### Accessibility & Automated Guardrails (Audit 1)
1. **Single-key shortcut off switch:** Add a persistent "Single-key shortcuts" toggle in Display / Keyboard help so voice-input users can disable global `/`, `?`, `,`, and `j`/`k` shortcuts (WCAG 2.1.4).
2. **`Escape` & focus-leave dismissal on `More` and `Details` disclosures** and viewport bounds on mobile `Details`.
3. **Diagram text-size reactivity:** Re-render Pele SVGs when Display text size changes (`100%` → `125%`).
4. **Repeatable browser/CI assertions:** Extend `script/ui-audit-capture.py` and Chromium specs to assert first-paint hit boxes inside clipping ancestors (`overflow: hidden`) at `390px`, 17-result combobox arrow scrolling, and real Tab focus-ring pixel diffs across Dark/Light/HC.

### Visual Hierarchy Exploration Directions (Audit 3 — Deferred for Dedicated Exploration)
All three options preserve the flat, hairline-bounded aesthetic (no drop shadows) and meet WCAG AA/AAA:
- **Direction A — 3-step tonal depth:** Give `.body > nav.rail` a distinct inspector fill (`#2B2934` dark / `#EFEDF4` light) and `.dia` bodies a recessed canvas fill (`#16151C` dark / `#F0EDF4` light) while keeping chrome at `#222128` / `#FDFCFE`.
- **Direction B — Typographic weight & rhythm:** Lift desktop workspace `H1` to `22px / 700`, weight table `thead th` to `600` in `--text` with `--rule2` bottom hairlines, and weight Request flow `.psg .stage` to `600`.
- **Direction C — Restrained accent for selection & high-value links:** Fill the current workspace tab with `--select-tint` + `600` weight, weight active rail items to `600`, and test a quiet slate link ink (`#ABC3D9` dark / `#37486A` light) on `.facts-line a`.
