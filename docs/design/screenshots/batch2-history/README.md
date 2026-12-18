# Unit History controls: capture evidence

Sixteen unchanged native viewport PNGs cover four states at **1440×900,
960×900, 640×900 and 390×900**, device scale factor **1**. Captures waited for
fonts, used reduced motion, and were not resized or sharpened. These are
viewport captures, not full-page screenshots.

## Inputs and identity

- Map base: `31e03d9dbb55183eea2390aa9b8e900b1f24a115`, plus uncommitted
  bounded History changes. This is **not** an invented candidate commit SHA.
  [Provenance](provenance.json) records the frozen source-file hashes and the
  SHA-256 of their ordered hash manifest.
- Testbed: `97a1b394565020411be184ee972ef82627ecb9f8` (Rails 8.0 variant).
- Producer: `3e8454ce29e9ff8ce88dfbe57363f85139a0b2ec`.
- Actual mounted runtime: Ruby **3.4.10**, Rails **8.0.0**, x86_64 Linux.
  Repository test runtime: Ruby **3.4.10**, Rails **8.1.4.1**.
- Fresh lane: two real full extractions on an isolated testbed copy with local
  dependency/host adaptations. Current generation is **2**, token
  `c90c50f4e7fcdf07`; [fresh index provenance](fresh-index-provenance.json)
  records its actual manifest hash. No commit table was published. Producer Git
  enrichment reports unavailable / shallow repository; the rendered unit falls
  back to metadata.git. This does not prove fresh populated Git-table extraction.
- Synthetic lane: isolated copies of the repository `HistoryIndex` fixture,
  two retained generations, time frozen at **2026-10-18T12:00:00Z**. Populated,
  30-day empty and author-filtered empty are rendering fixtures, not real testbed
  commit history. Fixture names, hashes and messages are synthetic. Original
  PNG content contains no injected fixture banner; captions, filenames and
  manifests identify this limitation. Images remain unchanged.

## Native originals

| State | Native PNGs |
|---|---|
| Fresh unavailable commit table; real extracted User | [1440](fresh-unavailable-1440.png), [960](fresh-unavailable-960.png), [640](fresh-unavailable-640.png), [390](fresh-unavailable-390.png) |
| **Synthetic** populated ApplicationJob | [1440](synthetic-populated-1440.png), [960](synthetic-populated-960.png), [640](synthetic-populated-640.png), [390](synthetic-populated-390.png) |
| **Synthetic** available table, empty 30-day User window | [1440](synthetic-empty-1440.png), [960](synthetic-empty-960.png), [640](synthetic-empty-640.png), [390](synthetic-empty-390.png) |
| **Synthetic** available table, empty author Nobody filter | [1440](synthetic-filtered-empty-1440.png), [960](synthetic-filtered-empty-960.png), [640](synthetic-filtered-empty-640.png), [390](synthetic-filtered-empty-390.png) |

[Fresh browser receipt](native-evidence.json) and
[synthetic browser receipt](populated-evidence.json) retain per-image dimensions,
SHA-256, geometry, control counts, browser errors, fetched asset/source hash
comparisons, axe nodes and automated native keyboard checks.

## Executed results and retained failures

- All 16 captures: zero recorded page errors, zero axe **violations**. axe
  **4.14.1** checked WCAG 2 A/AA, WCAG 2.1 AA and best-practice tags.
- Separately, **16 incomplete color-contrast results**, one per capture. These
  require review; zero violations is not a contrast or accessibility certificate.
- Automated native Tab/Enter reaches and submits retained generation comparison
  in all 16 cases. Four populated cases exercise expand and collapse; unavailable
  and empty cases assert no ineffective expand control/hint. Empty windows keep
  range recovery; unavailable tables omit range/group/dock controls.
- Original full suite: **1647 examples, 1 failure, 6 pending**. Focused suite:
  **100 examples, 0 failures, 0 pending**. Full lint: **488 files, 0 offenses**.
- The exact schema parity failure, not just its count, reproduces on base:
  `woods_diagrams_spec.rb[1:1]`, same description, source line, exception class,
  stack sequence and five `Model7 schema` cases (Accounts, Billing, Blog, Admin,
  Catalog). Base focused run: **4 examples, 1 failure, 0 pending**.
  [Paired report](schema-failure-comparison.json) removes only the randomized
  fixture-root message prefix and environment paths; it does not claim the full
  base suite passed. [Base source verification](base-source-verification.json)
  independently byte-compares 700 app/lib/spec/gemspec files to the pinned base
  Git archive. The original full-suite failure is not erased or waived.
- Original systemic audit: **69 route×viewport attempts**, **39 successful layout
  snapshots**, **30 HTTP 404s**. Defaults target PrintRun/PrintRunsController,
  absent from this testbed. This is a fixture/route mismatch, not an established
  History defect. No base systemic rerun or complete cross-route acceptance.
- First native capture hit a browser target crash/resource warning; complete
  retry receipts remain distinct. First populated attempt failed collapse with
  `3 != 0`; the corrected capture runner adds event settling. The original
  failure remains evidence, not a product fix or a silently discarded result.

[Aggregated results and limits](validation-summary.json).

## Native visual inspection and remaining acceptance

Two originals inspected at native size: `fresh-unavailable-390.png` and
`synthetic-populated-1440.png`. Text is legible. The phone capture shows the
unavailable explanation, retained comparison and no ineffective controls. Its
horizontal unit-tab rail begins with a partially clipped preceding item; this
is retained, not retouched. The desktop fixture shows range/group controls,
commit rows and focused expand-all button. The expand-all label sits very close
to the following timeline link; no clean-layout or whole-page sign-off is claimed.
The synthetic capture also visibly carries a Build differs warning; it was not
suppressed. The original lacks an in-product synthetic banner as noted above.

No human keyboard journey, screen-reader pass, manual contrast acceptance,
independent reviewer sign-off or full systemic UI acceptance was completed.
Automated keyboard checks are not human accessibility review. The synthetic
available metadata.git case is request-test evidence, not an extra screenshot
lane. No optional synthetic-unavailable captures were added because fresh
unavailable already covers that state.

A separate local offline gallery source accompanies this evidence with every
native PNG, these JSONs and sanitized receipt copies. Original local receipts
remain unmodified in the task's temporary evidence directory; only unnecessary
local environment paths are omitted/replaced in public copies. No publication,
commit, release or approval is implied. Public-artifact guard review remains
required before committing or publishing evidence.

## Parent serial verification

After the parallel validation workers finished, the coordinating process reran the selected regression suite serially with the same pinned producer, owning Gemfile, qualified bundle and Chromium wrapper. Result: **43 examples, zero failures, zero pending**. Includes the new History controls, existing History requests and author filters. This selected rerun does not replace or relabel the original full-suite result as green. Full-suite schema byte parity remains a separately reproduced baseline failure.
