# Static architecture evidence: draft preview evidence

## Scope and provenance

- Distinguish indexed references, configured capabilities and declarations from observed execution in pages and diagram exports.
- Preserve original relationship mechanisms and disclose absent/partial attribution, including singular-safe warning text.
- Give the five named architecture columns appropriate group semantics.

Map code revision: `86e6ee19c10b7ce20c47ba2859212fb4d65e6d02`. The subsequent evidence-only commit does not change runtime source.
Qualified reader/producer dependency: Woods `3e8454ce29e9ff8ce88dfbe57363f85139a0b2ec` (unchanged).
Source testbed revision: `97a1b394565020411be184ee972ef82627ecb9f8`. Ruby 3.4.10, Rails 8.1.4.1; Linux x86_64.

These are current engine captures in a minimal native Rails/Puma preview host over retained published inputs. They are **not** a fresh extraction on a mounted testbed, observed runtime execution, or full accessibility acceptance. The Flow lane uses the repository's published index fixture; the other lanes use retained testbed indexes. The qualified dependency revision is not a claim about the writer that originally generated every retained input.

## Native captures

PNG scale is 1, viewport height 900px, fonts loaded before capture. Each capture has zero automatic axe-core 4.14.1 violations for WCAG 2 A/AA, 2.1 AA and best-practice rules. Manual `incomplete` results remain in [machine evidence](evidence.json). Served CSS/JavaScript body hashes are checked against this lane's runtime files. Do not interpret zero automatic violations as a manual contrast or screen-reader verdict.

| State | Viewport | Native image | Body / root width |
|---|---|---|---|
| runtime | 1440 × 900 | [runtime-1440.png](runtime-1440.png) | 1440 / 1440 |
| integrations | 1440 × 900 | [integrations-1440.png](integrations-1440.png) | 1440 / 1440 |
| runtime | 960 × 900 | [runtime-960.png](runtime-960.png) | 960 / 960 |
| integrations | 960 × 900 | [integrations-960.png](integrations-960.png) | 960 / 960 |
| runtime | 640 × 900 | [runtime-640.png](runtime-640.png) | 791 / 640 |
| integrations | 640 × 900 | [integrations-640.png](integrations-640.png) | 791 / 640 |
| runtime | 390 × 900 | [runtime-390.png](runtime-390.png) | 390 / 390 |
| integrations | 390 × 900 | [integrations-390.png](integrations-390.png) | 390 / 390 |

The machine record's `route` is the entry route. For Schema `related-origin`, the runner then follows User's posts association to Post and verifies the Back to User · posts link before capturing. For Flow, it scrolls the actual response summary into view. For readability `text-xl`, it selects Display's XL text setting; this is not browser zoom. For `focus-clearance`, it advances native Tab to the third Explain trigger and verifies its center is unobscured before capturing.

## Verification and limits

Focused candidate run: **87 examples, zero failures, zero pending**. The exact selected files are shown in this command:

```sh
umask 022; bundle _2.6.7_ check && bundle _2.6.7_ exec rspec spec/requests/landscape_closeout_spec.rb spec/requests/landscape_components_spec.rb spec/requests/landscape_spec.rb spec/requests/product_language_spec.rb spec/woods_map/container_relationships_spec.rb spec/woods_map/landscape_context_spec.rb spec/woods_map/landscape_export_spec.rb spec/woods_map/landscape_services_spec.rb spec/woods_map/landscape_spec.rb --format json --out <receipt.json>
```

The actual run pinned the absolute owning Gemfile, `GEM_HOME=GEM_PATH=/opt/dash/gems`, PATH including `/opt/dash/gems/bin`, the qualified Woods checkout, `BUNDLE_PATH=/opt/data/workspace/suite-transfer-20261211/ruby-bundle`, `BUNDLE_WITHOUT=''`, and a Chromium wrapper through `WOODS_MAP_BROWSER`. `<receipt.json>` denotes the per-lane captured JSON output, not an additional spec.

Two 640px preview states retain body width 791px while the viewport/root are 640px. They are defect evidence, not passing containment checks. Configured-People/SVG/assistive-technology and full mounted-testbed acceptance remain open.

The preview is a review aid, not the mandatory fresh mounted-testbed acceptance lane. Keep this PR Draft until required browser evidence and review are satisfied. No whole-ticket, integration, merge or release approval is asserted.
