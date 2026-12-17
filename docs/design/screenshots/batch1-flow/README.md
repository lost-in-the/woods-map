# Request flow and Lifecycle evidence: retained-input preview

> Historical preview only. [Fresh mounted-testbed validation](../mounted-flow/README.md)
> now supplies the extraction, four-width captures and scoped accessibility evidence
> missing from this snapshot. The provenance and limitations below still apply to
> these retained-input images, not to the new mounted captures.

## Scope and provenance

- Preserve callback guards, commit/rollback boundaries, numbering and every asynchronous target; reject lossy producer delegation and use the complete local renderer.
- Show supplied response conditions and alternatives across Request flow, Trail and Lifecycle; hidden subtrees cannot suppress the missing-outcome notice, and unknown provenance stays unknown.
- Contain response prose without suppressing intentional diagram/table scrolling.

Map code revision: `755e0b75ac208802b41740df571a0313fec4e47f`. The subsequent evidence-only commit does not change runtime source.
Qualified reader/producer dependency: Woods `3e8454ce29e9ff8ce88dfbe57363f85139a0b2ec` (unchanged).
Source testbed revision: `97a1b394565020411be184ee972ef82627ecb9f8`. Ruby 3.4.10, Rails 8.1.4.1; Linux x86_64.

These are current engine captures in a minimal native Rails/Puma preview host over retained published inputs. They are **not** a fresh extraction on a mounted testbed, observed runtime execution, or full accessibility acceptance. The Flow lane uses the repository's published index fixture; the other lanes use retained testbed indexes. The qualified dependency revision is not a claim about the writer that originally generated every retained input.

## Native captures

PNG scale is 1, viewport height 900px, fonts loaded before capture. Each capture has zero automatic axe-core 4.14.1 violations for WCAG 2 A/AA, 2.1 AA and best-practice rules. Manual `incomplete` results remain in [machine evidence](evidence.json). Served CSS/JavaScript body hashes are checked against this lane's runtime files. Do not interpret zero automatic violations as a manual contrast or screen-reader verdict.

| State | Viewport | Native image | Body / root width |
|---|---|---|---|
| response | 1440 × 900 | [response-1440.png](response-1440.png) | 1440 / 1440 |
| missing-outcome | 1440 × 900 | [missing-outcome-1440.png](missing-outcome-1440.png) | 1440 / 1440 |
| response | 960 × 900 | [response-960.png](response-960.png) | 960 / 960 |
| missing-outcome | 960 × 900 | [missing-outcome-960.png](missing-outcome-960.png) | 960 / 960 |
| response | 640 × 900 | [response-640.png](response-640.png) | 640 / 640 |
| missing-outcome | 640 × 900 | [missing-outcome-640.png](missing-outcome-640.png) | 640 / 640 |
| response | 390 × 900 | [response-390.png](response-390.png) | 390 / 390 |
| missing-outcome | 390 × 900 | [missing-outcome-390.png](missing-outcome-390.png) | 390 / 390 |

The machine record's `route` is the entry route. For Schema `related-origin`, the runner then follows User's posts association to Post and verifies the Back to User · posts link before capturing. For Flow, it scrolls the actual response summary into view. For readability `text-xl`, it selects Display's XL text setting; this is not browser zoom. For `focus-clearance`, it advances native Tab to the third Explain trigger and verifies its center is unobscured before capturing.

## Verification and limits

Focused candidate run: **39 examples, zero failures, zero pending**. The exact selected files are shown in this command:

```sh
umask 022; bundle _2.6.7_ check && bundle _2.6.7_ exec rspec spec/requests/response_branch_journey_spec.rb spec/views/response_branches_spec.rb spec/woods_map/lifecycle_producer_async_spec.rb spec/woods_map_request_flow_layout_browser_spec.rb spec/woods_map_response_branches_browser_spec.rb --format json --out <receipt.json>
```

The actual run pinned the absolute owning Gemfile, `GEM_HOME=GEM_PATH=/opt/dash/gems`, PATH including `/opt/dash/gems/bin`, the qualified Woods checkout, `BUNDLE_PATH=/opt/data/workspace/suite-transfer-20261211/ruby-bundle`, `BUNDLE_WITHOUT=''`, and a Chromium wrapper through `WOODS_MAP_BROWSER`. `<receipt.json>` denotes the per-lane captured JSON output, not an additional spec.

Fresh source-concordance and complete header/copy-path journeys remain unqualified. Fixture response branches are retained published inputs, not newly extracted branches or observed responses.

The preview is a review aid, not the mandatory fresh mounted-testbed acceptance lane. Keep this PR Draft until required browser evidence and review are satisfied. No whole-ticket, integration, merge or release approval is asserted.
