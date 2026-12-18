# Structure: native evidence and baseline attribution

24 unchanged native Chromium PNGs: six states × 1440, 960, 640 and 390 CSS pixels; 900px high, device scale 1, fonts loaded. These are the original captures, including failures; none were resized or replaced. The local gallery opens each original at native resolution.

## Outcome and limits

- Domain is exactly three service identities, not a key-unit dependency graph. Native Enter navigation reached the typed service unit at every capture width.
- Supplemental live verification matches **every ordered typed identity** against the published reader: Views **42**, Ungrouped **27**, User cluster **43**. Known members include Views `shared/_error_messages.html.erb` and `posts/_card.html.erb`; Ungrouped `User` and `ApplicationRecord`; User cluster `User` and `SessionsHelper`. See [member verification](member-verification.json).
- Missing namespace group and unavailable Packwerk package metadata are distinct states. Missing base-file data is explicitly unavailable, not inferred from the key unit.
- Zero reported axe violations across the 24 captures does **not** mean accessibility acceptance: each retains a `color-contrast` incomplete. [Original audits, geometry, asset hashes and journeys](evidence.json) remain intact.
- **Known visual limitation:** the desktop graph column renders `Key unit…`; the full `Key unit graph for <group>` accessible name and key-unit title are present. The 96px cells have scrollWidth 137. This is not silently green.
- **Body containment fails on both revisions:** 960px namespace body 1016px; 640px namespace/package body 791px. The root stays viewport-wide. Exact paired measurements below prove no measured candidate delta, not a waiver or a fix. At narrower widths, indexed-file cells also remain visually clipped/local-scroll content; the originals preserve this reading limitation.

## Same-input paired overflow

Base then candidate used the same isolated Rails app, extraction, Ruby, browser, port and route-input script. Only the woods-map gem source changed from detached base to candidate; a harness output-arm variable names the receipt. Package output differs semantically between revisions, but its route and published input are identical. [Raw base](base-overflow.json), [raw candidate](candidate-overflow.json), and [runtime/index/source provenance](provenance.json).

| Route grouping | Width | Base body / root | Candidate body / root | Delta |
|---|---:|---:|---:|---:|
| namespace | 1440 | 1440 / 1440 | 1440 / 1440 | 0 / 0 |
| package | 1440 | 1440 / 1440 | 1440 / 1440 | 0 / 0 |
| namespace | 960 | 1016 / 960 | 1016 / 960 | 0 / 0 |
| package | 960 | 960 / 960 | 960 / 960 | 0 / 0 |
| namespace | 640 | 791 / 640 | 791 / 640 | 0 / 0 |
| package | 640 | 791 / 640 | 791 / 640 | 0 / 0 |
| namespace | 390 | 390 / 390 | 390 / 390 | 0 / 0 |
| package | 390 | 390 / 390 | 390 / 390 | 0 / 0 |

## Source and runtime

Map is base `31e03d9dbb55183eea2390aa9b8e900b1f24a115` **plus dirty source**, not an invented candidate commit. The provenance records the tracked-diff SHA-256 and per-file capture-time source fingerprint, including untracked test/changelog sources; the current source still matches that captured manifest. The existing screenshot assets matched their served CSS/JS bytes.

Producer: `3e8454ce29e9ff8ce88dfbe57363f85139a0b2ec`. Testbed: `97a1b394565020411be184ee972ef82627ecb9f8`, `apps/rails-8.0`; fresh generation 1, 364 indexed units. Runtime is Ruby 3.4.10, Rails 8.0.0, sqlite3 2.1.0 and Puma 8.2.0. No provider exercised. This is native mounted validation, not the original container runtime: a Gemfile overlay adapts Ruby/gem paths and mutex_m, and [the isolated initializer adaptation](testbed-adaptation.diff) removes retired Console settings.

## Validation and remaining gates

Existing recorded focused suite: **104 examples, 0 failures**. Full suite: **1649 examples, 2 failures, 6 pending**; not green. Schema byte-equivalence failure has a separate base reproduction. History picker 640px wall-time timeout is unclassified; the parent owns its serial rerun. Existing RuboCop receipt: **488 files, 0 offenses**. No suites were launched by this baseline/evidence task.

Systemic audit **exited 1 on both arms**: 69 route×viewport snapshots per arm, the same three History empty-state orphan-shortcut warnings at desktop/tablet/phone. [Base log](systemic-base.log), [candidate log](systemic-candidate.log). The systemic route list does not include Structure; do not substitute it for the dedicated containment check.

Remaining: body containment, desktop graph-label truncation, manual axe-incomplete review, History timeout classification, human acceptance, physical-device touch and 200% browser zoom. Synthetic pagination browser coverage was not run here; request-test pagination membership remains separate evidence. No product fix, publication or release is implied. Both task-owned servers on port 18623 stopped; final HTTP probe refused connection (curl exit 7).

## Capture index

| State | 1440 | 960 | 640 | 390 |
|---|---|---|---|---|
| namespace-root-evidence | [1440](namespace-root-evidence-1440.png) | [960](namespace-root-evidence-960.png) | [640](namespace-root-evidence-640.png) | [390](namespace-root-evidence-390.png) |
| domain-exact-members | [1440](domain-exact-members-1440.png) | [960](domain-exact-members-960.png) | [640](domain-exact-members-640.png) | [390](domain-exact-members-390.png) |
| views-members | [1440](views-members-1440.png) | [960](views-members-960.png) | [640](views-members-640.png) | [390](views-members-390.png) |
| cluster-members | [1440](cluster-members-1440.png) | [960](cluster-members-960.png) | [640](cluster-members-640.png) | [390](cluster-members-390.png) |
| missing-group | [1440](missing-group-1440.png) | [960](missing-group-960.png) | [640](missing-group-640.png) | [390](missing-group-390.png) |
| package-unavailable | [1440](package-unavailable-1440.png) | [960](package-unavailable-960.png) | [640](package-unavailable-640.png) | [390](package-unavailable-390.png) |

## Parent serial verification

After the parallel validation workers finished, the coordinating process reran the selected regression suite serially with the same pinned producer, owning Gemfile, qualified bundle and Chromium wrapper. Result: **23 examples, zero failures, zero pending**. Includes exact-membership requests, Components and the entire History picker browser file, including the prior 640px timeout. This selected rerun does not replace or relabel the original full-suite result as green. Full-suite schema byte parity remains a separately reproduced baseline failure.
