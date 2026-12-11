# WDS-272 mounted graph evidence

Actual Graph tab on the normally extracted `woods-testbed` rails-8.0 blog, generation2.
No injected index states. B6-Graph / D-32 / existing #208.

- Size + individually selected typed relationship: [1440](size-owned-edge-1440.png), [960](size-owned-edge-960.png), [640](size-owned-edge-640.png), [390](size-owned-edge-390.png).
- Focused selected card under Size: [1440](size-focused-1440.png), [960](size-focused-960.png), [640](size-focused-640.png), [390](size-focused-390.png).
- [Exact source hashes, loaded versions, PNG dimensions/hashes and limitations](provenance.json).
- [Actual keyboard, frame and per-state axe results](acceptance.json).

All eight PNGs are native DPR1, 1000px high, captured after fonts loaded and individually inspected.
Mounted JS/CSS response SHA256 matches the reviewed local source, not merely a branch label.
Map base `c8dcf7ce66b419d245040e64620d3f5d5194d144` plus source hashes in the receipt identifies the precommit candidate.
Woods at capture `552f3fe495b1d237e6cc6c36a449221737837531`; testbed `97a1b394565020411be184ee972ef82627ecb9f8`.
Ruby3.4.10, mounted Rails8.0.0, Map0.1.0, Woods2.2.1.alpha; actual sibling gem paths verified by Rails runner.
Task-local testbed Console-removal initializer adaptation remains outside this PR.

## Exercised behavior

Native keyboard ArrowRight selects a node; `e` opens incident-edge choices, ArrowDown then Enter selects an exact typed edge, and Escape returns focus to the canvas.
Type/Weight/Size keep exact node positions, outer dimensions, zoom, pan, selected node and lit edge.
Focus centres the selected card and restores the exact previous frame when toggled off.
At four widths there were no page/console errors or document horizontal overflow.
The shallow extracted testbed publishes no commit window, so Churn is unavailable here, not invented.
Churn, long card fitting and composed changed/timeline marks have separate explicitly synthetic Chromium regression coverage.

## Acceptance still held

Axe4.14.1, WCAG2A/AA/2.1AA and best-practice tags: eight picker-open/closed scans report zero violations.
Two incomplete rules remain: `aria-prohibited-attr` (existing `.gcanvas-hud` has an aria-label without a role) and `color-contrast` (includes obscured/scrolled content and symbolic controls).
Their manual closure is unverified. Zero automated violations is **not** accessibility certification or a waiver.
Full raw scans are retained in the task-local `map-final-axe/` evidence directory; compact per-width results are in acceptance.json.
The canonical systemic audit exits1: the same30 missing PrintRun fixture routes produce404;39 successful snapshots match the baseline exactly, with zero layout regressions.
This is not a complete green69-case audit. PR stays draft pending closure or explicit maintainer decision on required evidence.

Local suite:1645 examples,0failures,6pending (macOS-only JavaScriptCore), seed10943.
Full RuboCop:487files,0offenses. Independent review found no scoped source blocker and validated the boundary-aware test oracle with mutations.
Intentional canvas pan/focus clips other nodes; native screenshots do not show every legend/status row on every viewport.
No physical-device, human usability, runtime callback/execution or performance certification is claimed.
