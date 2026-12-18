# Unavailable Units filters: draft preview evidence

## Scope and provenance

- Separate the requested type from the effective selection.
- When a requested type is unavailable, explain that state and preserve all-types discovery rather than silently showing an empty result.
- Preserve valid empty types and escape the originally requested value.

Map code revision: `1106e33baac6601a03e25f831dd87988a4ccedad`. The subsequent evidence-only commit does not change runtime source.
Qualified reader/producer dependency: Woods `3e8454ce29e9ff8ce88dfbe57363f85139a0b2ec` (unchanged).
Source testbed revision: `97a1b394565020411be184ee972ef82627ecb9f8`. Ruby 3.4.10, Rails 8.1.4.1; Linux x86_64.

These are current engine captures in a minimal native Rails/Puma preview host over retained published inputs. They are **not** a fresh extraction on a mounted testbed, observed runtime execution, or full accessibility acceptance. The Flow lane uses the repository's published index fixture; the other lanes use retained testbed indexes. The qualified dependency revision is not a claim about the writer that originally generated every retained input.

## Native captures

PNG scale is 1, viewport height 900px, fonts loaded before capture. Each capture has zero automatic axe-core 4.14.1 violations for WCAG 2 A/AA, 2.1 AA and best-practice rules. Manual `incomplete` results remain in [machine evidence](evidence.json). Served CSS/JavaScript body hashes are checked against this lane's runtime files. Do not interpret zero automatic violations as a manual contrast or screen-reader verdict.

| State | Viewport | Native image | Body / root width |
|---|---|---|---|
| unavailable | 1440 × 900 | [unavailable-1440.png](unavailable-1440.png) | 1440 / 1440 |
| valid | 1440 × 900 | [valid-1440.png](valid-1440.png) | 1440 / 1440 |
| unavailable | 960 × 900 | [unavailable-960.png](unavailable-960.png) | 960 / 960 |
| valid | 960 × 900 | [valid-960.png](valid-960.png) | 960 / 960 |
| unavailable | 640 × 900 | [unavailable-640.png](unavailable-640.png) | 640 / 640 |
| valid | 640 × 900 | [valid-640.png](valid-640.png) | 640 / 640 |
| unavailable | 390 × 900 | [unavailable-390.png](unavailable-390.png) | 390 / 390 |
| valid | 390 × 900 | [valid-390.png](valid-390.png) | 390 / 390 |

The machine record's `route` is the entry route. For Schema `related-origin`, the runner then follows User's posts association to Post and verifies the Back to User · posts link before capturing. For Flow, it scrolls the actual response summary into view. For readability `text-xl`, it selects Display's XL text setting; this is not browser zoom. For `focus-clearance`, it advances native Tab to the third Explain trigger and verifies its center is unobscured before capturing.

## Verification and limits

Focused candidate run: **19 examples, zero failures, zero pending**. The exact selected files are shown in this command:

```sh
umask 022; bundle _2.6.7_ check && bundle _2.6.7_ exec rspec spec/requests/indexed_navigation_spec.rb spec/requests/units_filter_state_spec.rb spec/woods_map/units_index_filter_state_spec.rb --format json --out <receipt.json>
```

The actual run pinned the absolute owning Gemfile, `GEM_HOME=GEM_PATH=/opt/dash/gems`, PATH including `/opt/dash/gems/bin`, the qualified Woods checkout, `BUNDLE_PATH=/opt/data/workspace/suite-transfer-20261211/ruby-bundle`, `BUNDLE_WITHOUT=''`, and a Chromium wrapper through `WOODS_MAP_BROWSER`. `<receipt.json>` denotes the per-lane captured JSON output, not an additional spec.

The earlier standalone broad run had 1,643 examples, one failure and six pending; its exact Schema parity failure matched unchanged base. It is not a green whole-suite result. Published-zero-type, ownership and Files retry/stacking journeys remain open.

The preview is a review aid, not the mandatory fresh mounted-testbed acceptance lane. Keep this PR Draft until required browser evidence and review are satisfied. No whole-ticket, integration, merge or release approval is asserted.
