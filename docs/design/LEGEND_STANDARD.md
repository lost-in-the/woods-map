# Diagram Legend Standard

Every diagram panel (`.dia`) in Woods Map uses the shared `_legend.html.erb` footer to decode its visual marks. Legends must follow these rules so diagrams read consistently across Graph, Schema/ERD, Lifecycle, Request flow, Trail, Landscape, and History.

## 1. Visual marks only in the key
- **Never leak raw Mermaid or ASCII syntax** (`<|--`, `..|>`, `-->`, `[ ]`, `[[ ]]`, `( )`) or English nouns (`label`, `crow's foot`) into the mark slot.
- Always render edge and shape marks via `legend_mark(:kind)` ([`app/helpers/woods_map/legend_helper.rb`](../../app/helpers/woods_map/legend_helper.rb)) — crisp `22×12` inline SVGs using `currentColor` — or color swatch squares (`<i class="sw ...">`) for node type/state tints.
- Every mark sits in a uniform `22px` `.lg-mark` slot with `user-select: none` so marks align vertically on narrow screens and never trap touch text-selection on iOS/Android.

## 2. Standard mark vocabulary

| Kind | Meaning | Used in |
|---|---|---|
| `:arrow` | Synchronous call, write, or directed relation | Sequence, Flowchart, Container flow, Graph, Landscape |
| `:dashed_arrow` | Async hop (new process or container) or return | Sequence, Flowchart, Lanes, Container flow, Trail |
| `:solid` | FK-backed association or same-process link | ERD, Graph, Trail |
| `:dashed` | Association without FK or non-association mechanism | ERD, Graph, Trail |
| `:inherit` | Class inheritance (solid line + open triangle) | Unit Class diagram |
| `:include` | Module/concern include (dashed line + open triangle) | Unit Class diagram |
| `:er_one` / `:er_zero` / `:er_many` | ER cardinality (`one`, `zero or more`, `many` crow's foot) | ERD, Unit Schema |
| `:container` / `:datastore` / `:external` | Architecture box, data store, external system | Container flow, Landscape |
| `:diamond` | Conditional branch (`if`/`unless`) | Lifecycle Flowchart |
| `:initial` | Initial state entry dot | State machine |
| `:transition` | Labeled state transition (`event [guard] / callbacks`) | State machine |
| `:unknown` | Not indexed or not checked (distinct from zero) | Hotspots, Impact, Schema, Coverage |
| `<i class="sw ...">` | Node type hue, focus unit, changed/blast state | Graph, History |

## 3. Keep legends compact; add a second band only for footnotes
`_legend.html.erb` uses a single band by default and expands to two bands only when a diagram carries an explanatory footnote:
1. **Key band (`.lg-items`):** Flex-wrapped `[mark] [concise 2–6 word label]` pairs. When no footnote is present, quiet provenance (`provenance:` — e.g. `namespace (views grouped) · gen 2`) sits inline at the right end of this row (`margin-left: auto`), avoiding a near-empty second footer.
2. **Meta band (`.lg-meta`):** Rendered **only when `note:` is present** (or when `items` is empty): short footnote on the left (e.g. `"Showing top 18 of 42 groups by links"`) and provenance on the right, separated from `.lg-items` by a hairline rule.

Never pack prose footnotes into the key band as empty-mark `['', '...']` entries; pass `note:` (or let `_legend.html.erb` promote blank-mark entries into `.lg-note`).

## 4. Keep copy short and Rails-native
- Labels decode *what the visual mark means* in 2–6 plain words (`call (same process)`, `async hop (new process)`, `FK-backed association`, `inherits`, `includes`).
- Avoid repeating UI chrome hints or internal extractor names inside the legend key.
