# WDS-272 mounted graph evidence

Actual Graph tab on the normally extracted `woods-testbed` rails-8.0 blog, generation 2.
No injected index states. B6-Graph / D-32 / existing #208.

- Size + individually selected typed relationship: [1440](size-owned-edge-1440.png), [960](size-owned-edge-960.png), [640](size-owned-edge-640.png), [390](size-owned-edge-390.png).
- Focused selected card under Size: [1440](size-focused-1440.png), [960](size-focused-960.png), [640](size-focused-640.png), [390](size-focused-390.png).
- [Exact source hashes, loaded versions, PNG dimensions/hashes and limitations](provenance.json).
- [Actual keyboard, frame and per-state axe results](acceptance.json).

All eight PNGs were refreshed after review6308762815's correction, native DPR1, 1000px high, after fonts loaded, and individually inspected at100%.
Mounted JS/CSS response SHA256 matches the reviewed local source, not merely a branch label.
Map parent `8ce13305149556971b98dbb6abdd949984d1b299` plus source hashes in the receipt identifies this precommit feedback candidate.
Woods runtime at capture `1545c66fc62f163cd97f273cd3c3556e711e827f`; generation2 was extracted at `552f3fe495b1d237e6cc6c36a449221737837531`; testbed `97a1b394565020411be184ee972ef82627ecb9f8`.
Ruby3.4.10, mounted Rails8.0.0, Map0.1.0, Woods2.2.1.alpha; sibling gem paths verified in the native lane.
Task-local testbed Console-removal initializer adaptation remains outside this PR.

## Exercised behavior

Native keyboard ArrowRight selects a node; `e` opens incident-edge choices, ArrowDown then Enter selects an exact typed edge, and Escape returns focus to the canvas.
Type/Weight/Size retain the exact document-space canvas rectangle, node positions, dimensions, zoom, pan, selected node and lit edge at all four widths.
Focus centres the selected card and restores the exact previous frame when toggled off.
There were no page/console errors or document horizontal overflow. Selected cards and picker text are legible.
Intentional canvas pan/focus clips other nodes and incident labels. The phone picker's second row is below the captured viewport/bottom navigation; normal page scrolling is needed. These images do not prove every control is simultaneously visible.
The shallow extracted testbed publishes no commit window: mounted Churn is unavailable, not invented.
Churn, global namespace collisions, fractional Focus A→B restoration, actual quadratic-loop hit geometry and coarse-pointer44px controls have separate explicitly synthetic Chromium coverage.

Parent acceptance:
- Full native suite: **1648 examples, 0 failures, 6 pending**, seed53540. Pending cases require macOS JavaScriptCore.
- Focused Chromium browser suite: **38 examples, 0 failures**, seed37164.
- Full RuboCop: **487 files, 0 offenses**.
- Independent desired-contract probe: **25/25 pass**. Fresh independent review: **12/12 assertion groups pass**, including old-CSS/controller negative controls.
- Initial342px parent probe failed because the updated runner already supplied the label that the parent injected again. The corrected harness requires exactly one Lens label, matching the shipped view; independent mutation checks still reproduce the original layout defect with old CSS. No runtime code was changed to satisfy that duplicate-label fixture.
- Three initially overlong/multi-expectation RSpec examples were split without dropping assertions; the subsequent full suite and lint above pass.

## Acceptance still held

Axe4.14.1, WCAG2A/AA/2.1AA and best-practice tags: eight picker-open/closed scans report zero automated violations.
The HUD role correction removes `aria-prohibited-attr` from these refreshed scans. **`color-contrast` remains incomplete**, including obscured/scrolled content and symbolic controls.
Manual contrast closure remains unverified. Zero automated violations is not accessibility certification or a waiver.
Full raw scans remain task-local in `map-final-axe/`; compact per-width results are in acceptance.json.
The fresh canonical audit still exits1: the same30 absent PrintRun routes produce404;39 successful snapshots match baseline exactly, with zero layout regressions. This is not a green69-case systemic audit.
PR remains draft pending required evidence closure or an explicit maintainer decision. New exact-head hosted CI and outside re-review remain separate gates.
No physical-device, human usability, runtime execution/callback or performance certification is claimed.
