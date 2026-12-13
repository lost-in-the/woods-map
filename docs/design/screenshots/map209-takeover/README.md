# PR #209 takeover verification

This directory records the final shared-Export correction, not acceptance of the whole PR.

## Mounted evidence

Native Chromium, DPR 1, fonts loaded, 1000px-high viewports at 1440/960/640/390px.
The host is the retained extracted `woods-testbed` Rails 8.0 app at testbed
`97a1b394565020411be184ee972ef82627ecb9f8`, generation 2 (364 units).
Runtime: Ruby 3.4.10, Rails 8.0.0 (native testbed lock); producer checkout
`64838681bd58718f36f66ece416b4a54f8e0ea67` (Woods #1194).
The extraction predates this renderer; **Build differs** is visible and is not hidden.
Map source is `deb59c5da545ca1efc334b14fbbf7622d565c99e` plus the takeover
runtime changes in the commit introducing this directory. The exact served assets
are fingerprinted in `acceptance.json`/`summary.json`; later test/docs-only edits do
not change those assets.

- No JavaScript: `pinned-nojs-{1440,960,640,390}.png`.
- Enhanced, Export open: `pinned-enhanced-{1440,960,640,390}.png`.
- Fallback, Export open: `pinned-failed-{1440,960,640,390}.png`.
- Failure state explicitly injects HTTP 503 for the graph-data request. It is not
  evidence of a natural outage, and the published index is not modified.
- Pointer center hits and native mouse/keyboard `.mmd` downloads passed in enhanced
  and forced-failure states at all four actual viewport widths. Menu cardinality,
  copy payload, pins, overflow and PNG dimensions are recorded in the JSON.
- Axe-core 4.14.1: zero automated violations with WCAG2A/AA/2.1AA/best-practice tags;
  **color-contrast remains incomplete** at all widths. This is not accessibility
  closure, a manual contrast verdict, or permission to merge.

## Local source verification

The qualified Woods #1194 producer passes **1,752 examples, 0 failures, 6 macOS-only
pending** (seed 39220), full RuboCop **507 files / no offenses**, and the independent
bounded-route DFS oracle. The Guide stream-cap fixture now supplies its own chat
factory; the unavailable-Ruby gate is separately asserted and production guards
are unchanged. Simulated unsupported-Ruby checks do not substitute for hosted Ruby
3.0 execution.

Fresh independent precommit review found no blocking source issue; selected suites
passed 88 and 69 examples, plus 1,500 independent route comparisons. Earlier parent
DFS coverage separately passed 1,200 cases. Counts certify bounded static routes,
not actual execution, exhaustive witnesses, or exact-two-hop endpoint UX.

## Remaining gates

The opt-in native HTTP-server suite reports 12 examples/9 failures on both the
candidate and unchanged `deb59c5` baseline: non-loopback discovery raises
`Errno::EAFNOSUPPORT` from `Socket.ip_address_list`/`getifaddrs`. This restricted
runtime cannot certify those cases; no network guard was changed to make them
pass. Hosted execution remains required.

Fresh Woods `main` at `7248fb5f07fc7452e211cadb390ffb8872f2f83e` does not preserve
the companion #1194 schema behavior. The unchanged parity assertion still fails
against that producer (11 focused examples, 1 parity failure; Guide checks pass).
Do not weaken parity, pin CI to an unmerged feature branch, or change upstream Woods
implicitly to conceal this dependency gap. Hosted CI/review must be reconciled at
the pushed Map head. #210 stacking waits for this foundation gate. Existing contrast
and missing PrintRun audit-corpus cases remain unwaived.
