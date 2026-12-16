# Search continuity evidence

[Offline native-image gallery](index.html) · [Browser geometry and interactions](browser-evidence.json) · [Exact provenance](provenance.json) · [Validation and failure classification](validation-summary.json)

Twelve original PNGs: name, path and complete-empty at **1440, 960, 640 and 390 × 900**, native device scale factor 1, dark theme, fonts loaded. PNG bytes, dimensions and hashes verified. The gallery keeps each image at native size inside a horizontally scrollable, keyboard-focusable region; open the PNG link for a separate original. Representative native text inspected at 390 (name), 640 (empty) and 1440 (path); no sharpening or resizing of originals.

| State | Native widths |
|---|---|
| Name: model filter and namespace grouping | [1440](name-1440.png) · [960](name-960.png) · [640](name-640.png) · [390](name-390.png) |
| Path: retained query and hidden name-mode state | [1440](path-1440.png) · [960](path-960.png) · [640](path-640.png) · [390](path-390.png) |
| Complete empty: clear filter and alternative-mode recovery | [1440](complete-empty-1440.png) · [960](complete-empty-960.png) · [640](complete-empty-640.png) · [390](complete-empty-390.png) |

## Source and runtime

Captured **before the candidate code commit**, on base `31e03d9dbb55183eea2390aa9b8e900b1f24a115` plus dirty source. Search view SHA-256 `979dfa108bfefc20d460c0853dd07f36f13eb836d3013d8b48678aff0c771eaa`; all changed source hashes are in provenance, not an invented candidate commit.

Fresh, isolated rails-8.0 extraction: 364 units, generation 1; testbed `97a1b394565020411be184ee972ef82627ecb9f8`, clean producer `3e8454ce29e9ff8ce88dfbe57363f85139a0b2ec`; Rails 8.0.0, Ruby 3.4.10. The copied testbed removes retired console settings only and loads schema into isolated SQLite, with no providers, seeds or embeddings. Mounted lane uses `BUNDLE_WITHOUT=production:test`; the separate spec lane does not exclude test dependencies. Served CSS, JavaScript and font hashes match their source files; see provenance.

## Executed browser coverage and limits

Chromium 158.0.8127.107, axe-core 4.14.1; WCAG 2 A/AA, 2.1 AA and best-practice checks: **zero violations across twelve captures**. Eight native interaction journeys passed: name→path→name preserves query/model/namespace, resets page and supports Back/Forward; complete-empty recovery links preserve state and clear only the requested filter. No page errors recorded and no document-level horizontal overflow at the captured widths. Path search displays 33 files independently of the retained model filter; URL continuity is not a claim that path results apply name-mode filtering.

**Eight incomplete axe rule results remain unresolved**, with every target and node reason retained in [axe-incomplete.json](axe-incomplete.json). Zero violations is not manual accessibility or contrast acceptance. Physical touch, real browser zoom, screen readers, light theme and broad provider behavior were not validated here.

The incomplete-empty heading is covered by a controlled request test, **not a mounted screenshot**: [original failing assertion](red-partial-empty.txt), [passing focused test](green-partial-empty.txt), [36-example independent focused run](independent-focused.txt). This is a presentation contract over injected incomplete search results, not proof of a naturally exhausted native index scan. No synthetic browser capture is represented as a real extraction state.

## Systemic comparison and original failures

The [original candidate audit](candidate-audit.log) retains missing PrintRun-route failures. The task-local adapted runner substitutes only native User/UsersController route inputs and leaves all assertions intact. Both [base](native-base-audit.log) and [candidate](native-candidate-audit.log) completed **69 checks**, with identical structural snapshots and **zero structural regressions**. Each retains three empty-history shortcut warnings (one per viewport). This is not a clean systemic pass or pixel-diff comparison.

Candidate suite: **1645 examples, 3 failures, 6 pending**. Completed base receipt: **1280 examples, 2 failures, 6 pending**, an unequal population, not a full paired pass. The same schema-parity example and five schema differences occur in both arms. Two candidate Trail browser examples and one base centered-sign-in example failed at Chromium startup with resource/thread-pool errors, not functional assertions. Serial resource reruns are separate and not claimed here. Original failure messages are retained in [validation-summary.json](validation-summary.json); raw original receipts remain task-local. Full lint: 487 files inspected, zero offenses.

This packet establishes bounded engineering evidence only. Human design acceptance, serial resource rerun disposition, commits, publication and release are outside this packet.

## Parent serial verification

After the parallel validation workers finished, the coordinating process reran the selected regression suite serially with the same pinned producer, owning Gemfile, qualified bundle and Chromium wrapper. Result: **32 examples, zero failures, zero pending**. Includes Search requests/presenter and the entire Trail handoff browser file, including the two cases that could not start Chromium during the concurrent full run. This selected rerun does not replace or relabel the original full-suite result as green. Full-suite schema byte parity remains a separately reproduced baseline failure.
