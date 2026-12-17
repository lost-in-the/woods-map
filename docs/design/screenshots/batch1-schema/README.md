# Typed Schema navigation: historical preview evidence

Current supplement: [fresh mounted-testbed captures and navigation](../mounted-schema/README.md).
The retained-input evidence below is historical. Its old Draft/promotion instructions are superseded
by the accepted Ready promotion; manual accessibility and wider acceptance limits remain explicit.

## Scope and provenance

- Keep explicitly selected ERD groups and report focus success only when the table is in the displayed group.
- Link published model/table counterparts by typed identity, not guessed names.
- Preserve a validated association origin when navigating to a related model Schema and returning.

Map code revision: `93aab084a4a46cf6ade19092ecd7e68b4bdd38e5`. The subsequent evidence-only commit does not change runtime source.
Qualified reader/producer dependency: Woods `3e8454ce29e9ff8ce88dfbe57363f85139a0b2ec` (unchanged).
Source testbed revision: `97a1b394565020411be184ee972ef82627ecb9f8`. Ruby 3.4.10, Rails 8.1.4.1; Linux x86_64.

These are current engine captures in a minimal native Rails/Puma preview host over retained published inputs. They are **not** a fresh extraction on a mounted testbed, observed runtime execution, or full accessibility acceptance. The Flow lane uses the repository's published index fixture; the other lanes use retained testbed indexes. The qualified dependency revision is not a claim about the writer that originally generated every retained input.

## Native captures

PNG scale is 1, viewport height 900px, fonts loaded before capture. Each capture has zero automatic axe-core 4.14.1 violations for WCAG 2 A/AA, 2.1 AA and best-practice rules. Manual `incomplete` results remain in [machine evidence](evidence.json). Served CSS/JavaScript body hashes are checked against this lane's runtime files. Do not interpret zero automatic violations as a manual contrast or screen-reader verdict.

| State | Viewport | Native image | Body / root width |
|---|---|---|---|
| counterpart | 1440 × 900 | [counterpart-1440.png](counterpart-1440.png) | 1440 / 1440 |
| related-origin | 1440 × 900 | [related-origin-1440.png](related-origin-1440.png) | 1440 / 1440 |
| counterpart | 960 × 900 | [counterpart-960.png](counterpart-960.png) | 960 / 960 |
| related-origin | 960 × 900 | [related-origin-960.png](related-origin-960.png) | 960 / 960 |
| counterpart | 640 × 900 | [counterpart-640.png](counterpart-640.png) | 640 / 640 |
| related-origin | 640 × 900 | [related-origin-640.png](related-origin-640.png) | 640 / 640 |
| counterpart | 390 × 900 | [counterpart-390.png](counterpart-390.png) | 390 / 390 |
| related-origin | 390 × 900 | [related-origin-390.png](related-origin-390.png) | 390 / 390 |

The machine record's `route` is the entry route. For Schema `related-origin`, the runner then follows User's posts association to Post and verifies the Back to User · posts link before capturing. For Flow, it scrolls the actual response summary into view. For readability `text-xl`, it selects Display's XL text setting; this is not browser zoom. For `focus-clearance`, it advances native Tab to the third Explain trigger and verifies its center is unobscured before capturing.

## Verification and limits

Focused candidate run: **102 examples, zero failures, zero pending**. The exact selected files are shown in this command:

```sh
umask 022; bundle _2.6.7_ check && bundle _2.6.7_ exec rspec spec/requests/edge_tiles_and_erd_focus_spec.rb spec/requests/erd_spec.rb spec/requests/schema_meaning_spec.rb spec/requests/schema_navigation_spec.rb spec/woods_map/erd_spec.rb spec/woods_map/schema_class_diagram_spec.rb spec/woods_map/schema_facts_database_spec.rb spec/woods_map/schema_view_spec.rb spec/woods_map/woods_diagrams_spec.rb --format json --out <receipt.json>
```

The actual run pinned the absolute owning Gemfile, `GEM_HOME=GEM_PATH=/opt/dash/gems`, PATH including `/opt/dash/gems/bin`, the qualified Woods checkout, `BUNDLE_PATH=/opt/data/workspace/suite-transfer-20261211/ruby-bundle`, `BUNDLE_WITHOUT=''`, and a Chromium wrapper through `WOODS_MAP_BROWSER`. `<receipt.json>` denotes the per-lane captured JSON output, not an additional spec.

Genuine ambiguous multi-database identities, active-group integration and manual accessibility acceptance remain open.

The preview is a review aid, not the mandatory fresh mounted-testbed acceptance lane. Keep this PR Draft until required browser evidence and review are satisfied. No whole-ticket, integration, merge or release approval is asserted.
