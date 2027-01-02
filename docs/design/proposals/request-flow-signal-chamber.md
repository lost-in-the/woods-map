# Proposal: Request Flow Signal Chamber (Gate & Before/After Compare)

**Status:** Design Proposal (Draft)
**Date:** 2026-12-22
**Scope:** Woods Map Rails Engine (`Request flow` tab at `/woods/units/controller/:id/passage`, `Impact` → `Flows` tab) + 1 follow-up Woods extractor item
**Posterity reference:** `X112 Signal Chamber` in [lost-in-the/visualizers#6](https://github.com/lost-in-the/visualizers/pull/6)

---

## 1. Problem

Today, **Request flow** (`/passage`) and **Impact → Flows** render a filter matrix, a callback ladder, and a static Mermaid sequence diagram. That answers *which* steps exist, yet leaves two high-frequency developer questions hard to verify under fatigue:

1. **Silent divergence across branches:** Why can a controller action return `200 OK` and run one `after_create_commit` callback while silently dropping a sibling callback or job enqueue behind an early return (for example, `return if creator.system?` in `Comment::Eventable`)?
2. **Input-to-outcome comparison:** Which exact gate separates a passing case (`Before`) from a failing or silent-drop case (`After`), and which Ruby file and line owns that gate?

## 2. Implementation Stack (Rails Engine — Not Blood)

This proposal targets Woods Map's **existing Ruby/Rails engine architecture** and does **not** use Blood or introduce a Node build step:

- **Server side (Ruby):** `WoodsMap::RequestFlowChamberBuilder` reads only the published Woods snapshot (`RepositoryGraph`, `W-7` per-action facts, `W-8` filter applicability, `W-14` best-effort flows) and emits a deterministic `chamber-spec.v1` JSON payload embedded in a `data-chamber-spec` attribute.
- **Client side (Stimulus + ES module):** A zero-dependency Stimulus controller (`app/javascript/woods_map/controllers/signal_chamber_controller.js`) pinned in `lib/woods_map/importmap.rb` renders the interactive SVG/Canvas gate diagram and `Before`/`After` comparison strip.
- **No-JS fallback (M1 / B-1):** When JavaScript is disabled, the page renders the existing filter matrix, numbered steps table, and anchored Ruby snippets with zero missing facts.
- **Visual tokens & copy:** Uses `app/assets/stylesheets/woods_map/tokens.css` verbatim ("Coop at Night" dark, light, and CVD themes), `WoodsMap::CopyHelper` (`PRODUCT_LANGUAGE.md`), and `_legend.html.erb` (`LEGEND_STANDARD.md`).

## 3. Visual Priorities & Alignment Contract

Early standalone experiments (`visualizer-experiments/v1`–`v3`) used a dark crimson theme with shared connector wires that clashed with Woods Map's visual priorities and caused scrubber/wire alignment drift. The Woods Map reskin (archived in `visualizers#6` and shown in [B10-Request-Flow-Chamber.png](../boards/B10-Request-Flow-Chamber.png)) enforces:

| Role | Token | Paired Mark (Never Colour Alone) |
|---|---|---|
| Selected stop, active case, primary action | `--select` (purple+) | Filled circle + bold label |
| `Before` comparison track & links | `--link` (cobalt+) | Dashed baseline pipe + `Before` chip |
| Passing / enqueued branch & static facts | `--fresh` (forest+) | `✓` glyph + `Static` chip |
| Changed cell & first-split highlight | `--mod` (sun / CVD cobalt+) | `Changed` chip + outline ring |
| Warning / caution | `--hot` (orange') | `▲` glyph + bordered chip |
| Blocking / early reject / silent drop | `--risk` (beak+) | `■` or `×` glyph + bold label |

**Geometry invariants:**
- **Unified column frame:** The 6-stop scrubber and the diagram share the exact same `.ch-inner` coordinate width (`0px` horizontal offset) with vertical dashed guide lines connecting each stop center to its station column.
- **4 distinct SVG wire lanes:** Connectors from the `.dia` panel bottom to the 2×2 source cards route on four separate horizontal bus heights (`+9px`, `+17px`, `+25px`, `+33px`) and two separate center-gutter X tracks (`midX - 6`, `midX + 6`) so wires never fuse into ambiguous junctions.
- **Responsive layout (`1440`, `960`, `640`, `390`):** Below `860px`, the diagram + scrubber scroll horizontally together as one unit (`min-width: 780px`), while the source cards stack in a single column below.

## 4. Index Data Coverage & Woods Dependency

Woods Map never guesses runtime behavior or reads live databases. Data separates cleanly into what already exists vs. one proposed Woods extractor addition:

| Chamber element | Source today | Gap / Follow-up |
|---|---|---|
| Entry route & controller action (`POST /cards/:card_id/comments`) | Published `W-7` per-action facts | Ready today |
| `before_action` filter gates (`:ensure_published`) | Published `W-8` filter applicability | Ready today |
| `after_create_commit` / callback fork & `job_enqueue` target | Published `W-5` lifecycle + `W-14` flows | Ready today |
| Guard predicates (`return if creator.system?`, `return if board.all_access?`) | Not yet extracted as structured branch predicates | **Proposed Woods W-item:** extract static early-return / conditional guard clauses (`guard_predicate`, `file`, `line`) on callbacks and called concern methods |
| Worker execution & external HTTP receipt | Unobserved by static analysis | Permanently marked **`Not checked`** (horizon zone) per `PRODUCT_LANGUAGE.md` rule 10 |

## 5. Proposed Rollout

1. **Decision gate (this PR):** Review [B10-Request-Flow-Chamber.png](../boards/B10-Request-Flow-Chamber.png) and confirm whether the Gate Chamber lives as a third view toggle beside `Flowchart | Sequence | Gates` on `/passage` (and expandable rows on `Impact → Flows`).
2. **Woods extractor PR (separate repo):** Publish static guard predicates on model callbacks and concern methods so gate branches derive 100% from the snapshot without hand-authored specs.
3. **Woods Map engine PR:** Ship `WoodsMap::RequestFlowChamberBuilder`, `signal_chamber_controller.js` via `importmap.rb`, request/system specs, `product_language_spec.rb` coverage, and 4-width axe-clean screenshots on `woods-testbed`.
