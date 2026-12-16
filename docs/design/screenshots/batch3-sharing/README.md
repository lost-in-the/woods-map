# feat(share): preview handoff scope and manual copy fallback

## Bounded change

Preview the exact shared URL, scope and snapshot semantics; exclude private notes and browser Back state; preserve pagination and mediated-warning filters; distinguish line anchors from inclusive ranges; and offer a visible selectable fallback when clipboard access is denied.

## Runtime and inputs

- Fresh isolated mounted Woods Testbed at `97a1b394565020411be184ee972ef82627ecb9f8`, Ruby 3.4.10, Rails 8.0.0.
- Unchanged clean producer `3e8454ce29e9ff8ce88dfbe57363f85139a0b2ec`. Native path/Ruby overlay and isolated retired-initializer migration are recorded in [provenance](provenance.json) and [adaptation](testbed-adaptation.diff). No seeds, providers or application access-control changes.
- Owning regression lane: Rails 8.1.4.1, same producer and qualified bundle with test dependencies enabled.
- Capture-time runtime files are fingerprinted in provenance; screenshots predate the signed code commit and are linked to the unchanged runtime bytes, not just a branch label.

## Actual validation

- Final serial full run: **1659 examples, one schema byte-parity failure, six macOS-only JavaScriptCore pending**. The exact failure and five schema witnesses independently reproduce on unchanged base with the same producer. This full run is not green.
- Selected parent serial regressions: **28 examples, zero failures or pending**.
- Full lint: **489 files, zero offenses**.
- **16 native unscaled PNGs**, device scale factor1, four requested widths1440/960/640/390, height900, verified PNG dimensions and SHA256.
- Automatic axe 4.14.1: **zero violations, 16 incomplete result groups**. [Incomplete checks](axe-incomplete.json) remain manual work; zero automatic violations is not complete accessibility acceptance.
- Mounted page exceptions: zero. Body/root overflow observations: `[]`.

## Limits and retained evidence

No new Markdown/JSON report or note-retention behavior. The explicit Trail handoff-summary opt-in remains separate. Parent browser regressions reproduce and correct short-viewport fallback clipping and sticky tabs covering the preview. Clipboard denial is deliberately instrumented and labelled. At 390px the mounted post-fallback summary pointer-close path was intercepted by the overlay; the native Escape close/reopen path was used instead. No full pointer, physical-device or assistive-technology acceptance is claimed.

Paired route-input-adapted systemic69-case audits preserve the original empty-History shortcut warnings. Raw audit absent-fixture404s and original full-run failures remain recorded, not reclassified as passing. Earlier integration, overflow, populated Git and manual accessibility limitations remain open. These isolated branches have not received combined integration qualification. Draft for independent visual review only; no whole-ticket completion, merge or release.

## Native captures

- [share-preview · 1440px](share-preview-1440.png)
- [denied-copy-fallback · 1440px](denied-copy-fallback-1440.png)
- [explicit-range · 1440px](explicit-range-1440.png)
- [unretained-trail-preview · 1440px](unretained-trail-preview-1440.png)
- [share-preview · 960px](share-preview-960.png)
- [denied-copy-fallback · 960px](denied-copy-fallback-960.png)
- [explicit-range · 960px](explicit-range-960.png)
- [unretained-trail-preview · 960px](unretained-trail-preview-960.png)
- [share-preview · 640px](share-preview-640.png)
- [denied-copy-fallback · 640px](denied-copy-fallback-640.png)
- [explicit-range · 640px](explicit-range-640.png)
- [unretained-trail-preview · 640px](unretained-trail-preview-640.png)
- [share-preview · 390px](share-preview-390.png)
- [denied-copy-fallback · 390px](denied-copy-fallback-390.png)
- [explicit-range · 390px](explicit-range-390.png)
- [unretained-trail-preview · 390px](unretained-trail-preview-390.png)

[Browser evidence](browser-evidence.json) · [Provenance and source hashes](provenance.json) · [Final full result](parent-final-full-summary.json) · [Original full result](parent-full-summary.json) · [Full lint](parent-lint-summary.json)
