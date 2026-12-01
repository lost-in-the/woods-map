# Rails Council & Practitioner Review — Woods Map (`ux/legibility-and-polish`)

**Date:** 2026-12-01  
**Reviewed against:** `ux/legibility-and-polish` (`413642f` + live Chromium captures)  
**Methodology:** [`rails-council`](file:///home/leah/.claude/skills/rails-council/SKILL.md) (6 Opus experts + 4-persona Junior/Mid/Senior/Primeagen practitioner panel, followed by Phase 3.5 code verification and ranked-choice vote).

Raw individual reports are archived locally in `/tmp/wm-panel/council-{dhh,sandi,nate,eileen,avdi,tenderlove,practitioners}.md`.

---

## Phase 3: Council & Practitioner Positions

### 1. DHH — Convention, Simplicity & Signal-to-Noise
- **Position:** Woods Map's underlying Rails analysis is genuinely strong and uniquely Rails-native, but buried under too many entry points, architecture-astronaut labels, and repeated controls.
- **Key Findings:**
  - **Three overlapping request views** (`Request flow`, controller `Lifecycle`, and `Trail`) trace the same controller action under three different names (hurts Junior & Mid).
  - **C4 jargon on a Rails monolith** (`Context L1 / Containers L2 / Components L3` on Landscape) feels foreign to everyday Rails developers.
  - **Repeated diagram chrome:** The same four Mermaid/export buttons repeat on every diagram frame; Graph opens with 13 checked filter boxes before the picture.
- **Keep:** Unknown permitted-param warning (`rush_tier`), model callback chain in Rails execution order, Code tab margin notes, and Impact's *"Needs review first"* + candidate tests.

### 2. Sandi Metz — Coupling, Message-Passing & Refactoring Safety
- **Position:** Woods Map shows *who depends on whom* well, but obscures *which messages objects send* and *how risky a change actually is* relative to the app.
- **Key Findings:**
  - **"Widely used" has no minimum floor** (`[VERIFIED]` — see Phase 3.5): a unit used by only 2 units gets flagged, and `"A change here reaches all of them"` only counts direct dependents.
  - **Sequence arrows drop the message:** Step 2's arrow is labelled `Manuscript` even though the Steps table right below says the call is `Manuscript.create!`.
  - **Ambiguous arrow direction in Mermaid Graph:** `belongs_to` and `has_many` both point away from `PrintRun`.
  - **Three unexplained caller counts on one unit:** `used by 9`, `6 references from 4 units`, and `12 units` appear without clarifying scope.
  - **Missing "Before you refactor" summary** uniting callers, callbacks, schema FKs, and tests in one pre-change checklist.

### 3. Nate Berkopec — Production Triage & Operational Signal
- **Position:** Woods Map's best production feature — distinguishing **inside-transaction** callbacks (`before_save`) from **`after_commit`** + async job handoffs — is drowned out by noisy, misordered warnings.
- **Key Findings:**
  - **"Widely used" alert fatigue** (`[VERIFIED]`): fires on 2-caller units (8 of 12 rows on Impact Warnings).
  - **Warnings tab inversion** (`[VERIFIED]`): `ImpactRisks#rows` sorts `hub` ("Widely used") **first**, burying `Callback change` below the fold — directly contradicting `Overview`'s `#triage` order.
  - **Controller Lifecycle hides the transaction boundary** (`—` on the model step) that the Model Lifecycle tab already surfaces clearly.
  - **Missing #1 Rails async bug rule:** No flag for **enqueuing a job inside a DB transaction** (before `after_commit`), while `"No retry policy"` assumes ActiveJob-only retries without noting queue-backend retries (Sidekiq/Solid Queue).

### 4. Eileen Uchitelle — ActiveRecord, Schema & Multi-DB Internals
- **Position:** Schema views are refreshingly honest about limits, but grade deliberate large-app schema choices too harshly while missing high-value ActiveRecord hazards.
- **Key Findings:**
  - **Asymmetric FK notes in Code margin** (`[VERIFIED]`): `belongs_to` shows `FK` / `no FK`, while `has_many ... dependent: :destroy` omits FK status even when Schema flags it as `Blocking`.
  - **Missing unindexed FK check:** Woods Map already has columns, FKs, and indexes, yet never flags a foreign-key column missing an index.
  - **No `dependent: :destroy` cascade radius:** `dependent:` is shown one association at a time; Impact never traces multi-hop delete cascades.
  - **Over-strict "Blocking" severity:** Missing DB FKs or FKs without AR associations are often deliberate in large/sharded Rails apps; reserve `Blocking` for combined hazards (e.g., `dependent: :destroy` + unindexed FK).
  - **Multi-DB boundaries** appear only as a KPI tile; `through` across DBs can be mislabelled `via join`.

### 5. Avdi Grimm — Narrative Clarity & Rails Language
- **Position:** Model Lifecycle and Request flow tell coherent stories; Controller Lifecycle, Trail, and the top bar still narrate the *extractor's internals* rather than the *application's behavior*.
- **Key Findings:**
  - **Extractor jargon leaking into UI** (`[VERIFIED]`): `flow assembled`, `process 0`, `the trace_flow assembler`, `Passage ladder`, `1 model events` (broken pluralization), `units indexed`, `gen 2`.
  - **Permanent yellow `⚠ Build differs` alarm** on every single page trains developers to tune out warnings (and doesn't say what to run to clear it).
  - **Trail opens with Warnings before Steps**, and half of those warnings are `"Widely used"` (a neutral fact, not a defect).

### 6. Aaron Patterson (tenderlove) — Runtime Precision & Honesty
- **Position:** Tables, limits, and Evidence columns are commendably honest, but one-line summaries frequently overclaim or simplify away critical Rails semantics.
- **Key Findings:**
  - **Wrong event scope in Code margin** (`[VERIFIED]`): `before_save` reads `"chain 1 of 2 on create"` only — dropping `update` and contradicting the Lifecycle tab.
  - **Incomplete callback chain** (`[VERIFIED]`): `Lifecycle::ORDER` omits `around_*` callbacks and `after_rollback`.
  - **False-positive "dependency cycles":** A standard Rails `has_many` + inverse `belongs_to` pair is flagged as a dependency cycle.
  - **Edge certainty is invisible on Graph:** A runtime-reflected `belongs_to` and a regex `code_reference` look identical.

### 7. Practitioner Panel — Junior, Mid, Senior Rails Devs & Primeagen Skeptic
- **What beats `ripgrep + vim` immediately:**
  1. Strong-params mismatch warning (`rush_tier` permitted with no model writer) on Request flow.
  2. Code tab margin notes beside callbacks, associations, and reverse callers (`called from`).
  3. Impact's risk-ranked diff + candidate `bin/rspec` list.
- **What breaks flow across all 4 personas:**
  - Disagreeing counts (`22 loc` on a 32-line file; `Graph 16` vs `12 units · 17 edges`).
  - Noisy `"Widely used"` on 2-caller units + permanent amber `Build differs` pill.
  - Four export buttons on every diagram frame; Schema opening on a 1-table, 0-relation group.
  - Overlapping controller `Request flow` vs controller `Lifecycle` vs `Trail`.

---

## Phase 3.5: Verification Against Code

| Claim | Source | Status | Exact Code Evidence |
|---|---|---|---|
| `"Widely used"` has no minimum caller floor (fires on 2 callers) | Sandi, Nate, Avdi, tenderlove, Practitioners | **`[VERIFIED]`** | [`lib/woods_map/trail_flags.rb:158-168`](file:///home/leah/lost-in-the/woods-map/lib/woods_map/trail_flags.rb#L158-L168) checks only membership in `analysis['hubs']` with zero minimum `dependent_count` threshold. |
| Impact Warnings tab sorts `"Widely used"` first, burying callbacks | Nate, Audit 2 | **`[VERIFIED]`** | [`lib/woods_map/impact_risks.rb:12`](file:///home/leah/lost-in-the/woods-map/lib/woods_map/impact_risks.rb#L12) has `KIND_PRIORITY = %w[hub callback migration schema security]`, whereas `TRIAGE_ORDER` (line 17) puts `hub` last. |
| `before_save` Code margin prints `"on create"` only, dropping `update` | tenderlove | **`[VERIFIED]`** | [`lib/woods_map/marginalia.rb:81`](file:///home/leah/lost-in-the/woods-map/lib/woods_map/marginalia.rb#L81) uses `Lifecycle::EVENTS.find` (first match only). |
| `has_many` omits FK status in Code margin while `belongs_to` includes it | Eileen | **`[VERIFIED]`** | [`lib/woods_map/marginalia.rb:56-64`](file:///home/leah/lost-in-the/woods-map/lib/woods_map/marginalia.rb#L56-L64) checks `foreign_key_enforced?` only in `when 'belongs_to'`. |
| `Lifecycle::ORDER` omits `around_*` callbacks and `after_rollback` | tenderlove | **`[VERIFIED]`** | [`lib/woods_map/lifecycle.rb:34-40`](file:///home/leah/lost-in-the/woods-map/lib/woods_map/lifecycle.rb#L34-L40). |
| `"1 model events"` pluralization bug + `"Passage ladder"` / `"trace_flow assembler"` leaks | Avdi | **`[VERIFIED]`** | [`lib/woods_map/lifecycle_stitching.rb:29`](file:///home/leah/lost-in-the/woods-map/lib/woods_map/lifecycle_stitching.rb#L29) and `entry_lifecycle.html.erb` / `trails/show.html.erb` info tips (fixed in this pass). |

---

## Phase 4: Cross-Examination

### Unanimous / Near-Unanimous Agreements (5–7 of 7 reviewers)
1. **Fix warning signal-to-noise immediately:** Put a sensible minimum floor on `"Widely used"` (e.g., `>= 5` dependents or top-percentile with floor), demote it below behavioral/schema risks on Impact Warnings, and stop flagging standard `has_many`/`belongs_to` inverse pairs as scary "cycles".
2. **Double down on Woods Map's unique Rails superpowers:** Strong-params mismatch detection, resolved callback order + transaction vs `after_commit` boundaries, Code margin notes, and Impact triage + candidate `bin/rspec`.
3. **Eliminate overlapping request views & extractor jargon:** Developers shouldn't have to guess between `Request flow`, controller `Lifecycle`, and `Trail`, nor decode `Passage ladder`, `FlowAssembler`, `C4 L1/L2/L3`, or `gen 2` without plain Rails framing.
4. **Collapse repeated diagram export chrome:** Four export buttons (`copy Mermaid`, `.mmd`, `Copy PR comment`, `Mermaid source`) on every diagram add visual clutter; tuck exports into a single `Export ▾` menu (keeping `Copy PR comment` one click away when relevant).

### Productive Tensions
- **Simplification vs. Precision (DHH vs. tenderlove/Eileen):** DHH wants fewer tabs/controls and Rails-only names; tenderlove and Eileen want *more* precision on edge certainty (reflected vs static), `around_*` callbacks, unindexed FKs, and `dependent: :destroy` cascades.
  - **Synthesis:** Put **clear answers first** (plain Rails language, fewer overlapping tabs, folded export menus) while **upgrading the underlying Rails signals** (accurate `create & update` callback events, unindexed FK warning, enqueue-inside-transaction warning, delete cascade radius, and edge-certainty styling).

---

## Phase 5: Ranked-Choice Vote (6 Council Members; 1st=3, 2nd=2, 3rd=1)

Grouped into canonical solution themes from each council member's ranked ballot:

| Theme | DHH | Sandi | Nate | Eileen | Avdi | tenderlove | **Total** | **1st-Place** |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **A. Calibrate warnings & risk precision** (hub floor, Warnings tab order, accurate `create & update` callbacks, tone down inverse-assoc cycles, calm status chip) | — | 3 | 3 | 2 | 1 | 3 | **12** | **3** |
| **B. High-value ActiveRecord & production rules** (enqueue-in-transaction, unindexed FK, `dependent: :destroy` cascade radius, multi-DB boundaries, edge certainty) | — | — | 2 | 3+1=4* | — | 3* | **9** | **2** |
| **C. Consolidate request views & narrative order** (merge/clarify Request flow vs controller Lifecycle, steps before warnings on Trail, message labels on sequence arrows, show tx step on controller flow) | 3 | 2 | 1 | — | 2 | — | **8** | **1** |
| **D. Rails-native language & chrome reduction** (drop C4/extractor jargon, shorter nav/rail, single Export menu, "Before you refactor" summary) | 2+1=3 | 1 | — | — | 3 | — | **7** | **1** |

*\*Note: Eileen and tenderlove's ballots split cleanly across Themes A and B; Theme A ("Calibrate warnings & risk precision") is the decisive #1 consensus winner with 12 points and 3 first-place votes.*

---

## Phase 6: Recommended Execution Plan

### Done in This Pass (Zero Spec-Contract Risk)
- Fixed Entry Lifecycle's glued double table (Operations table leads; swimlane table folded beneath).
- Shortened wrapping rail headings (`Lifecycle`, `Routes`, `Schema`, `Outline`), removed the 26px empty bullet-gutter indent on unkeyed rail lists, and converted `static limits` to calm non-clickable prose.
- Fixed `"1 model events"` pluralization and stripped `"the trace_flow assembler"` / `"Passage ladder"` leaks from Entry Lifecycle & Trail tooltips/notes.

### Next Up — High-Consensus Product & Spec-Level Changes (Recommended Order)
1. **Signal-to-Noise & Accuracy Pass (Theme A — #1 Vote):**
   - Add a minimum caller floor (e.g., `>= 5` dependents) to `"Widely used"` in `TrailFlags` (and demote it to neutral reach metadata rather than a red/amber warning).
   - Align `ImpactRisks#rows` (Warnings tab) with `Overview`'s triage order so `callback` / `schema` / `migration` risks always appear above `"Widely used"` (updating `spec/woods_map/impact_risks_spec.rb`).
   - Fix `Marginalia#callback_note` to report all matching events (e.g., `on create & update` for `before_save`) and include `FK / no FK` notes on `has_many` / `has_one` associations.
   - Tone down `Build differs` from a permanent yellow alarm on every page to a calm status pill unless the user opens status details (and tell them the exact command to refresh).
2. **Production & ActiveRecord Power Signals (Theme B — #2 Vote):**
   - Flag **job enqueued inside a DB transaction** (non-`after_commit` callback with `jobs_enqueued`).
   - Flag **unindexed foreign-key columns** using already-extracted `foreign_keys` + `indexes` metadata.
   - Surface **`dependent: :destroy` cascade radius** and distinguish reflected vs. static edges visually on Graph.
3. **Request-View Consolidation & Chrome Reduction (Themes C & D — #3 & #4):**
   - Label Sequence diagram arrows with the actual method call (`Manuscript.create!`) instead of just `Manuscript`.
   - Consolidate controller `Request flow` + controller `Lifecycle` (or clearly differentiate them) and move `Steps` ahead of `Warnings` on Trail when all warnings are informational.
   - Collapse the 4 repeated diagram export buttons into a single compact `Export ▾` menu and replace C4 `L1/L2/L3` labels with plain Rails architecture terms.
