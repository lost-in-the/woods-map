# Mounted Request flow and Lifecycle validation

## What this establishes

Fresh `woods:extract` on an isolated `woods-testbed` `apps/rails-8.0` checkout,
with this PR's engine mounted at `/woods`. No index payload was injected or copied
from the earlier retained-input preview. These are static indexed alternatives,
not observations that a request took a branch or a callback ran.

The earlier [retained-input preview](../batch1-flow/README.md) remains historical
and explicitly labelled. Its synthetic producer/delegation probes are still synthetic.

## Exact provenance

- Map runtime: `8c5b4509f0051938169868f45a94c4768162186f`; this evidence-only follow-up changes no runtime files.
- Woods reader and extraction producer: `3e8454ce29e9ff8ce88dfbe57363f85139a0b2ec`, clean checkout, version `2.2.2.alpha`.
- Testbed: `97a1b394565020411be184ee972ef82627ecb9f8`, `apps/rails-8.0`.
- Ruby 3.4.10 (+PRISM), Rails 8.0.0, Puma 8.2.0, SQLite3 2.1.0, Bundler 2.6.7, Linux x86_64.
- Chromium 158.0.8127.107, Playwright 1.66.0, axe-core 4.14.1.
- Fresh full extraction: 364 units, generation 1, published `2026-12-17T00:15:09Z`.
  The [validation receipt](validation.json) records the pointer/token and active payload manifest SHA-256.
  Git enrichment reported `shallow_repository`; the UI's unknown freshness is not silently upgraded to concordance.
- Loaded gem paths were verified against the pinned Map and Woods checkouts before capture.
  Each of the 28 captures checked 27 served engine CSS/JS response bodies against its actual source bytes;
  [evidence.json](evidence.json) records those relative source names and SHA-256 values.

### Native fixture adaptations (not product changes)

[The native Gemfile overlay](native-overlay.txt) keeps the app's dependency pins,
changes Ruby 3.3 to the authorized native Ruby 3.4 lane, replaces container-only gem
paths with the pinned checkouts, and adds `mutex_m` for the older Minitest dependency.
The mounted lane uses `BUNDLE_WITHOUT=production:test`; the separate owning Map
RSpec lane includes the test group and runs on Rails 8.1.4.1. No gem was installed.

The unadapted testbed boot command `bundle _2.6.7_ exec rails runner 'puts Rails.version'`
failed with `Woods::ConfigurationError: The Woods Console MCP server was removed in Woods 2.2.0`.
Following that dependency's documented migration, only the isolated testbed's
`config/initializers/woods_console.rb` removed `console_mcp_enabled = true` and
`console_redacted_columns`; the original checkout was preserved. No access gate or CSP was weakened.
A mistaken validation-only `index_path=` adaptation failed with `NoMethodError` and
was reverted to the shipped `index_dir=` before the successful boot/extraction.

Then, under the native overlay:

```sh
umask 022
bundle _2.6.7_ check
bundle _2.6.7_ exec rails db:prepare
bundle _2.6.7_ exec rails woods:extract
bundle _2.6.7_ exec rails server -b 127.0.0.1 -p 18712
```

## Four-width native captures

Every PNG is unscaled, device scale factor 1, 900px high, after fonts loaded.
PNG headers and hashes were checked. Body and root scroll widths equal the requested
1440/960/640/390px viewport in all 28 states. Diagram/table scroll regions are intentional.

| State | Design | 1440 | 960 | 640 | 390 |
|---|---|---|---|---|---|
| response | [B8-Passage](../../boards/B8-Passage.html) | [1440](response-1440.png) | [960](response-960.png) | [640](response-640.png) | [390](response-390.png) |
| missing-outcome | [B8-Passage](../../boards/B8-Passage.html) | [1440](missing-outcome-1440.png) | [960](missing-outcome-960.png) | [640](missing-outcome-640.png) | [390](missing-outcome-390.png) |
| entry-lifecycle | [B6-Lifecycle](../../boards/B6-Lifecycle.html) | [1440](entry-lifecycle-1440.png) | [960](entry-lifecycle-960.png) | [640](entry-lifecycle-640.png) | [390](entry-lifecycle-390.png) |
| sequence | [B6-Lifecycle](../../boards/B6-Lifecycle.html) | [1440](sequence-1440.png) | [960](sequence-960.png) | [640](sequence-640.png) | [390](sequence-390.png) |
| flowchart | [B6-Lifecycle](../../boards/B6-Lifecycle.html) | [1440](flowchart-1440.png) | [960](flowchart-960.png) | [640](flowchart-640.png) | [390](flowchart-390.png) |
| lanes | [B6-Lifecycle](../../boards/B6-Lifecycle.html) | [1440](lanes-1440.png) | [960](lanes-960.png) | [640](lanes-640.png) | [390](lanes-390.png) |
| mailer | [B8-Passage](../../boards/B8-Passage.html) | [1440](mailer-1440.png) | [960](mailer-960.png) | [640](mailer-640.png) | [390](mailer-390.png) |

Request flow and controller Lifecycle retain `if @post.save`, `redirect_to 303`
and `render 422` with original-file source links. `new` honestly reports no
established response outcome. Post's sequence, flowchart and lanes retain
`title_changed?`, the commit boundary and NotifySubscribersJob. The caller is App,
not an invented Browser → Taggable call. Mailer assignments remain @user L6 / @post L7.

## Accessibility and interaction results

- All 28 mounted pages: **zero automatic axe violations** under WCAG 2 A/AA,
  2.1 AA and best-practice rules. The 724 incomplete node occurrences are retained
  with selectors/reasons; they are not deleted or relabelled as automatic passes.
- Solid HTML foreground/background composition diagnostics have no gradient
  backgrounds and a minimum recorded ratio of 5.05:1. These supplement visual
  inspection of the new response copy; they do not substitute CSS `color` for SVG `fill`.
- All 344 SVG incomplete occurrences were separately checked using actual SVG
  fill against background pixels with the Full size control and centered scrolling.
  The two labels wider than 390px were checked at both horizontal ends. Every
  sampled background rectangle exceeds 4.5:1. See [contrast.json](contrast.json).
  The diagnostic temporarily hides text to reveal its background; it does not
  modify saved native captures, application source, access controls or CSP.
- Keyboard-only Tab → Enter follows Trace from here and preserves response branch
  context in Trail at all four widths. Tab → Enter switches Lifecycle to flowchart
  and retains its guard. Skip reaches `main-content`; Display opens and Escape
  closes. XL Display text preserves body/root containment at all four widths.
  [Exact per-width results](validation.json) distinguish this from native browser zoom.
- Representative native response screenshots were inspected at 100% at 960/640/390,
  plus desktop sequence and mobile lanes. Response text and links remain legible.
  Phone fit-width diagrams are small: Full size plus the steps/text equivalent,
  rather than enlarged screenshots, supplies readable detail.

### Harness failures retained, not product defects

The first keyboard probe targeted nonexistent `/trails` rather than the shipped
`/trail` link and failed before navigation. Correcting only the selector produced
the four successful journeys above. Initial SVG sampling mixed document and
viewport coordinates and reported `page.screenshot: Clipped area is either empty
or outside the resulting image`; centered, viewport-relative clips and split wide
labels resolved that harness failure. An exploratory overflow-removal diagnostic
changed the canvas geometry and was rejected as acceptance evidence. Only the
unchanged mounted geometry plus actual Full size control is used for final pixel results.

## Local regression results and limits

Owning Map test environment: Ruby 3.4.10, Rails 8.1.4.1, the same pinned Woods,
explicit owning Gemfile and qualified native bundle path; test group enabled.

```sh
umask 022
bundle _2.6.7_ check
bundle _2.6.7_ exec rspec spec/requests/response_branch_journey_spec.rb spec/views/response_branches_spec.rb spec/woods_map/lifecycle_producer_async_spec.rb spec/woods_map/lifecycle_callback_truth_spec.rb spec/woods_map/entry_lifecycle_callback_truth_spec.rb
WOODS_MAP_BROWSER=<native Chromium wrapper> bundle _2.6.7_ exec rspec spec/woods_map_request_flow_layout_browser_spec.rb spec/woods_map_response_branches_browser_spec.rb
```

27 focused examples + 20 Chromium examples, **47 passing, zero failures/pending**.
No runtime defect was demonstrated and no production code changed during this follow-up.
This is not a full-suite, all-theme, physical-device, native browser zoom or
screen-reader certification. Required mounted/four-width evidence and scoped
contrast/keyboard checks are now supplied; independent review and Leah's final
GitHub approval remain separate. No merge or release is requested.
