# Mermaid text URLs

Scope: D-25 (woods-map#57, #66), constraint 3 of
[mermaid-diagram-types.md](../mermaid-diagram-types.md), FR-6, E-6. M3,
[woods-map#5](https://github.com/lost-in-the/woods-map/issues/5).

Every diagram the map draws can be fetched as plain Mermaid text from a
stable URL. Agents reviewing a pull request get the chart without scraping
HTML. The text is byte for byte what the panel draws, plus a final newline.

## Grammar

| Diagram | URL | Parameters (closed choices; unknown values fall back to the page's default) |
|---|---|---|
| Schema ER | `/woods/units/:type/:identifier/schema.mmd` | — |
| Lifecycle | `/woods/units/:type/:identifier/lifecycle.mmd` | `event` = create, update or destroy; `view` = flowchart or lanes (the sequence when omitted). On a controller, job or mailer: `action_name` (the first action when omitted) and `view` = flowchart or lanes ([entry lifecycle](entry-lifecycle.md)) |
| State machine | `/woods/units/state_machine/:identifier/lifecycle.mmd` | — (a state machine unit's lifecycle is its state diagram; transitions that carry structured callbacks, woods#796, are labelled with them) |
| Graph neighbourhood | `/woods/units/:type/:identifier/graph.mmd` | `depth` = 1 or 2; `direction` = both, dependents or dependencies; `types[]`, `via[]` |
| Passage | `/woods/units/:type/:identifier/passage.mmd` | `action_name` |
| History | `/woods/units/:type/:identifier/history.mmd` | `view` = xychart (the `timeline` when omitted); `range` = 30d or 365d |
| Cross-unit timeline | `/woods/history.mmd` | `units[]` = `type:identifier` (required); `range` |
| Impact paths | `/woods/impact.mmd` | `focus` (required), `depth`, `types[]`, `via[]`, `show` |
| ERD chunk | `/woods/erd.mmd` | `chunk` = 1…n; `by` = namespace or database; `columns` = keys or all |

- `:identifier` is the unit's identifier as on its page. Dots and slashes are fine (`users/show.html.erb`). A `.mmd` suffix is never read as part of one, because the `.mmd` routes come before the glob routes.
- Only the route sets the format (the `mmd` path default). A query parameter cannot turn a page into text.
- The routes read the generation currently published, as the pages do. The answer names it in an `X-Woods-Generation` header. There is no generation parameter yet (W-11).
- Each panel's ⤓ `.mmd` link (`a[data-mermaid-url]`, `rel="alternate"`, `type="text/plain"`) is the URL for that exact view. The Share menu can reuse it.
- Every route also answers as `.md` (woods-map#76): the same text as a GitHub pull-request comment, in a ```` ```mermaid ```` fence with one line linking the page and the `.mmd` URL, as `text/markdown`. A `.md` follows every rule below. A comment longer than GitHub's 65,536 characters is 422 with the reason. The Landscape's text routes (`landscape.mmd`, `landscape/:diagram.mmd`) follow these rules too. See [pr-comment-share.md](pr-comment-share.md).
- Absolute URLs, such as a 422's page link, start at `config.public_url` when one is set.

## Answers

| Status | When | Body |
|---|---|---|
| 200 `text/plain` | the diagram is within its budget | the Mermaid text, `Content-Disposition: inline` with a `.mmd` file name |
| 422 | the diagram is over its R-4 budget | the reason ("41 tables is over the ER budget of 40") and the page that lists everything; never a truncated diagram |
| 400 | `/woods/impact.mmd` without a focus | how to name one |
| 404 | an unknown unit or chunk, a tab the type does not have, an impact range (Woods' report is the range export, D-1) | what is missing |
| 401 | credentials are configured (`token` or `basic_auth`) and valid credentials (`Authorization: Bearer`, session cookie, or `Authorization: Basic`) are missing | `WWW-Authenticate: Bearer` (or `Basic` when `basic_auth` is configured without `token`). A `?token=` is never exchanged on these routes, so no token ends up in a URL that gets shared |
| 403 | the host's `authorize` hook or the access gate refuses (no remote auth configured, untrusted `Host`, or foreign origin) | one line, with no index facts |
| 503 | no published index | one line |

## Limits

- Structurizr DSL and LikeC4 need container attribution (W-9, [woods#759](https://github.com/lost-in-the/woods/issues/759)) and are not served.
- GitHub renders Mermaid 11.16.1 (woods-map#76). `spec/diagrams/github_mermaid_spec.rb` parses every generated text with that build, and every one parses, `swimlane-beta` included. A type newer than it would carry a "may not render on GitHub" mark in the panel; none is generated. [pr-comment-share.md](pr-comment-share.md) has the table.
