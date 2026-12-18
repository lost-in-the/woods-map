# Shared readability and focus clearance: draft preview evidence

## Scope and provenance

- Scope enlarged-text rail sizing to the breakpoint where the rail exists, preserving the narrow single-column layout.
- Reserve mobile scroll clearance for fixed bottom navigation and its safe area so Explain triggers remain reachable.
- Preserve desktop reading-width limits and intentional local table/diagram scrolling.

Map code revision: `573f9c8933e9d29c9ebcfe56d4ab3af4df18891d`. The subsequent evidence-only commit does not change runtime source.
Qualified reader/producer dependency: Woods `3e8454ce29e9ff8ce88dfbe57363f85139a0b2ec` (unchanged).
Source testbed revision: `97a1b394565020411be184ee972ef82627ecb9f8`. Ruby 3.4.10, Rails 8.1.4.1; Linux x86_64.

These are current engine captures in a minimal native Rails/Puma preview host over retained published inputs. They are **not** a fresh extraction on a mounted testbed, observed runtime execution, or full accessibility acceptance. The Flow lane uses the repository's published index fixture; the other lanes use retained testbed indexes. The qualified dependency revision is not a claim about the writer that originally generated every retained input.

## Native captures

PNG scale is 1, viewport height 900px, fonts loaded before capture. Each capture has zero automatic axe-core 4.14.1 violations for WCAG 2 A/AA, 2.1 AA and best-practice rules. Manual `incomplete` results remain in [machine evidence](evidence.json). Served CSS/JavaScript body hashes are checked against this lane's runtime files. Do not interpret zero automatic violations as a manual contrast or screen-reader verdict.

| State | Viewport | Native image | Body / root width |
|---|---|---|---|
| text-xl | 1440 × 900 | [text-xl-1440.png](text-xl-1440.png) | 1440 / 1440 |
| focus-clearance | 1440 × 900 | [focus-clearance-1440.png](focus-clearance-1440.png) | 1440 / 1440 |
| text-xl | 960 × 900 | [text-xl-960.png](text-xl-960.png) | 960 / 960 |
| focus-clearance | 960 × 900 | [focus-clearance-960.png](focus-clearance-960.png) | 960 / 960 |
| text-xl | 640 × 900 | [text-xl-640.png](text-xl-640.png) | 640 / 640 |
| focus-clearance | 640 × 900 | [focus-clearance-640.png](focus-clearance-640.png) | 791 / 640 |
| text-xl | 390 × 900 | [text-xl-390.png](text-xl-390.png) | 390 / 390 |
| focus-clearance | 390 × 900 | [focus-clearance-390.png](focus-clearance-390.png) | 390 / 390 |

The machine record's `route` is the entry route. For Schema `related-origin`, the runner then follows User's posts association to Post and verifies the Back to User · posts link before capturing. For Flow, it scrolls the actual response summary into view. For readability `text-xl`, it selects Display's XL text setting; this is not browser zoom. For `focus-clearance`, it advances native Tab to the third Explain trigger and verifies its center is unobscured before capturing.

## Verification and limits

Focused candidate run: **26 examples, zero failures, zero pending**. The exact selected files are shown in this command:

```sh
umask 022; bundle _2.6.7_ check && bundle _2.6.7_ exec rspec spec/requests/enlarged_text_shell_browser_spec.rb spec/requests/explanation_focus_clearance_browser_spec.rb spec/woods_map_display_browser_spec.rb spec/woods_map_navigation_accessibility_spec.rb spec/woods_map_navigation_ui_spec.rb --format json --out <receipt.json>
```

The actual run pinned the absolute owning Gemfile, `GEM_HOME=GEM_PATH=/opt/dash/gems`, PATH including `/opt/dash/gems/bin`, the qualified Woods checkout, `BUNDLE_PATH=/opt/data/workspace/suite-transfer-20261211/ruby-bundle`, `BUNDLE_WITHOUT=''`, and a Chromium wrapper through `WOODS_MAP_BROWSER`. `<receipt.json>` denotes the per-lane captured JSON output, not an additional spec.

The 640px focus-clearance preview retains body width 791px with a 640px viewport/root. This is not a clean containment result. Native browser zoom, assistive technology, Guidelines/storage/reset and whole-ticket acceptance remain open.

The preview is a review aid, not the mandatory fresh mounted-testbed acceptance lane. Keep this PR Draft until required browser evidence and review are satisfied. No whole-ticket, integration, merge or release approval is asserted.
