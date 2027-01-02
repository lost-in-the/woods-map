# Sharing preview and mobile touch-close correction

The Share overlay now has an explicitly named Close button in a persistent header. At390px and coarse-pointer widths its target is at least44×44px. Closing synchronously clears the manual-copy fallback and closes the disclosure; reopening shows a fresh preview. Existing URL, generation, private-note, Back-state and source-range contracts are unchanged. No producer, note retention or shared tab changes.

## Actual mounted touch journey

- Same isolated freshly extracted testbed and pinned producer as [provenance](provenance.json): Ruby3.4.10/Rails8.0.0; owning specs Rails8.1.4.1.
- Native Chromium touchscreen events at **390×900 and390×280**, plus mouse control1440×900: open → deny clipboard → select exact fallback → hit-tested Close → closed/fallback removed → hit-tested reopen → fresh preview/no stale fallback. Explicit Close also remains hit-testable at panel scroll end. No locator click auto-scroll is used for those activations.
- The exact desired-contract probe fails at published base2a54b292 in all three cases because an explicit touch exit is absent; all three corrected cases pass. See [red control](touch-close-red-control.json).
- Independent source-only corrective review found no blocker in this small delta; not formal GitHub approval or whole-ticket acceptance.

## Validation

- Final serial full suite: **1661 examples, one independently reproduced baseline schema-parity failure, six macOS-only pending**. Full suite is not green. All earlier suite file paths are retained.
- Selected parent serial: **29 examples, zero failures/pending**; [full receipt](touch-close-full-summary.json), [selected receipt](touch-close-serial-summary.json).
- Full lint: **489 files, zero offenses**.
- **28 native PNGs**: refreshed four-width preview/denied-copy/range/unretained states plus12 focused open/denied/dismissed/reopened captures, including390×280. Dimensions/SHA verified, device scale1. Served CSS/JavaScript bytes match frozen source.
- Axe4.14.1: zero automatic violations, 28 incomplete result groups retained in [manual checks](axe-incomplete.json). Physical device, AT, native zoom and manual contrast acceptance remain open.
- Paired systemic69cases per arm: identical structural snapshots; same three baseline History warnings retained. Not a clean audit or pixel equivalence claim.

## Boundaries

This correction supersedes the earlier disclosed mobile Escape-only exit limitation. Original failing/interrupted full runs remain in the earlier evidence summaries. Prior overflow, fresh populated Git, controlled delta/test evidence and combined integration limits remain open. The old snapshot/relationship comparison panel and other implementation branches are unchanged. No whole-ticket closure, merge or release.

## Native images

- [share-preview · 1440×900](share-preview-1440.png)
- [denied-copy-fallback · 1440×900](denied-copy-fallback-1440.png)
- [explicit-range · 1440×900](explicit-range-1440.png)
- [unretained-trail-preview · 1440×900](unretained-trail-preview-1440.png)
- [share-preview · 960×900](share-preview-960.png)
- [denied-copy-fallback · 960×900](denied-copy-fallback-960.png)
- [explicit-range · 960×900](explicit-range-960.png)
- [unretained-trail-preview · 960×900](unretained-trail-preview-960.png)
- [share-preview · 640×900](share-preview-640.png)
- [denied-copy-fallback · 640×900](denied-copy-fallback-640.png)
- [explicit-range · 640×900](explicit-range-640.png)
- [unretained-trail-preview · 640×900](unretained-trail-preview-640.png)
- [share-preview · 390×900](share-preview-390.png)
- [denied-copy-fallback · 390×900](denied-copy-fallback-390.png)
- [explicit-range · 390×900](explicit-range-390.png)
- [unretained-trail-preview · 390×900](unretained-trail-preview-390.png)
- [touch-open · 390×900](touch-open-390x900.png)
- [touch-denied-copy · 390×900](touch-denied-copy-390x900.png)
- [touch-dismissed · 390×900](touch-dismissed-390x900.png)
- [touch-reopened · 390×900](touch-reopened-390x900.png)
- [touch-open · 390×280](touch-open-390x280.png)
- [touch-denied-copy · 390×280](touch-denied-copy-390x280.png)
- [touch-dismissed · 390×280](touch-dismissed-390x280.png)
- [touch-reopened · 390×280](touch-reopened-390x280.png)
- [touch-open · 1440×900](touch-open-1440x900.png)
- [touch-denied-copy · 1440×900](touch-denied-copy-1440x900.png)
- [touch-dismissed · 1440×900](touch-dismissed-1440x900.png)
- [touch-reopened · 1440×900](touch-reopened-1440x900.png)
