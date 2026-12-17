# Fresh mounted-testbed Schema navigation evidence

This supplements the accepted historical [static previews](../batch1-schema/README.md).
Ready-for-review promotion is preserved. This is an evidence-only addition: no product code changes,
merge, release, owner waiver or whole-ticket acceptance.

## Exact inputs and runtime

- Map candidate: `84accae889d0b9e243753b08eab2e563d8203d3b` (runtime unchanged by this evidence commit).
- Woods producer and reader: `3e8454ce29e9ff8ce88dfbe57363f85139a0b2ec`, clean source checkout.
- Testbed: `97a1b394565020411be184ee972ef82627ecb9f8`, isolated `apps/rails-8.0` variant.
- Linux x86_64, Ruby 3.4.10, Rails 8.0.0, SQLite 2.1.0, Puma 8.2.0, Bundler 2.6.7.
- Chromium 158.0.8127.107, device scale factor 1, requested/native viewport height 900px, fonts ready.

Fresh `bundle _2.6.7_ exec rake woods:extract` completed successfully after `rails db:prepare`.
Generation 1 contains 364 units (15 models, 11 database tables). The producer and reader are the same
pinned dependency. [Provenance](provenance.json) records the actual generation token, payload manifest
hash, overlay hashes, dependency versions and adaptations. No retained fixture or synthetic index injection
supplies these captures. These are published static facts, not observed application business execution.
Git enrichment is unavailable because the testbed checkout is shallow; this does not establish source freshness.

The native host uses an external Gemfile overlay: Ruby 3.4 instead of the app's 3.3 pin, pinned local gem
paths instead of container mounts, and `mutex_m` for the existing legacy test dependency. No gems installed.
Mounted app: `BUNDLE_WITHOUT=production:test`; owning request/unit specs: `BUNDLE_WITHOUT=''`.
The original app boot refused retired Console settings. The isolated validation testbed removes only
its two `config.console_*` lines per the shipped migration instructions; this is not a production or host change.

## Exercised journeys

At **each** of 1440, 960, 640 and 390 CSS pixels:

1. User Schema → typed `database_table:table:users` Schema → Back to User Schema.
2. User's in-row `posts` association → Post Schema, with `origin_type=model`,
   `origin_identifier=User`, `origin_association=posts`, `by=database`, `columns=all` preserved.
3. Back to User · posts → the exact `#association-posts` row.
4. Fresh entry, genuine native Tab traversal to that in-row Post Schema anchor, then Enter → Post.

All four journey sets passed. No page errors, no root/body horizontal overflow at any capture.
Served CSS/JavaScript response hashes match candidate runtime files. These assertions do not extend to
ambiguous multi-database or 40↔41 cross-group integration acceptance.
The first capture harness expected a nonexistent label, “Model Schema · User”; it was corrected to the
shipped “Back to User Schema”. Original failure retained; product source was not changed to satisfy it.

## Native captures

Design reference: [B6-Schema](../../boards/B6-Schema.html) and [B6-ERD](../../boards/B6-ERD.html).

| State | 1440 | 960 | 640 | 390 |
|---|---|---|---|---|
| model | [1440 × 900](model-1440.png) | [960 × 900](model-960.png) | [640 × 900](model-640.png) | [390 × 900](model-390.png) |
| table | [1440 × 900](table-1440.png) | [960 × 900](table-960.png) | [640 × 900](table-640.png) | [390 × 900](table-390.png) |
| related-origin | [1440 × 900](related-origin-1440.png) | [960 × 900](related-origin-960.png) | [640 × 900](related-origin-640.png) | [390 × 900](related-origin-390.png) |
| association-return | [1440 × 900](association-return-1440.png) | [960 × 900](association-return-960.png) | [640 × 900](association-return-640.png) | [390 × 900](association-return-390.png) |

Native PNG dimensions and hashes, routes, served assets, geometry and original axe node results are in
[evidence.json](evidence.json). Model/table/related views are top-of-page captures; association-return
is the actual anchored landing, not a separate URL-only visit. Desktop table and phone related-origin
originals were visually inspected: text and return/counterpart controls are readable; no rescaling or sharpening.

## Accessibility investigation

All **16** captured states report **zero automatic axe-core 4.14.1 violations** for WCAG 2 A/AA,
2.1 AA and best practice. Native Tab/Enter association navigation passes at all four widths.
This is not full manual or assistive-technology accessibility clearance.

The original color-contrast incompletes are preserved, not discarded: **827 node occurrences** across
16 states. Investigation found 364 “contains an image node”, 257 partially obscured, 193 overlapped,
9 non-text-character and 4 too-short-content occurrences. These are occurrences, not 827 unique defects.
Scrolling every named element into view and inspecting computed colors yields diagnostic ancestor-CSS
ratios **6.09–14.40:1**. SVG fill/paint and icon semantics make those ratios insufficient to certify the
actual pixels; no automatic violation is relabeled a pass, and no incomplete is silently waived.
[Per-target diagnostic results](contrast-investigation.json) retain reasons, text, colors, bounds and ratios.
Actual SVG painted-background contrast, all-theme checks and screen-reader/manual acceptance remain
explicit review limits. No concrete contrast code defect was established by this diagnostic.

## Local tests and remaining gates

Fresh candidate rerun: **102 examples, zero failures, zero pending**, with [example identities](focused-results.json).
The selected command is the nine-file Schema command in the [historical receipt](../batch1-schema/README.md#verification-and-limits),
using the candidate Gemfile, pinned Woods checkout, native bundle, Bundler 2.6.7 and `umask 022`.
The request/unit lane uses Rails 8.1.4.1; the mounted integration lane above uses Rails 8.0.0.
No full-suite, all-database, all-theme, formal approval or hosted-CI claim is made.

Fresh extraction, changed counterpart/association journeys, four-width captures and accessibility
investigation are now supplied for independent review. Manual accessibility and the wider parent-ticket
cross-group/multi-database work remain open. Accepted static promotion and Ready state are not undone.
