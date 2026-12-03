# Woods Map

A Rails Engine that turns a published [Woods](https://github.com/lost-in-the/woods)
index into a code-comprehension explorer mounted inside your application:
read each unit as Rails runs it, follow references and data passages, see
lifecycles, relationship graphs, schema and history, and share change-impact
reports with links that open on the interesting part.

Status: M1 Reading, M2 Passage, M3 Diagrams (Lifecycle, Schema, ERD, Landscape), M4 History, M4b Impact, M5 Graph, M6 Trail and M8 Staging are implemented; M7 Guide is implemented behind `guide_enabled = true` (off by default). See [`docs/design/plan.md`](docs/design/plan.md) for the milestone plan, decision log, boards and design study (active work is tracked in GitHub issues).

```ruby
# Gemfile (move outside :development if mounting in staging/production)
gem "woods-map", "~> 0.1", group: :development

# config/routes.rb
if defined?(WoodsMap::Engine) && (Rails.env.development? || ENV["WOODS_MAP"] == "1")
  mount WoodsMap::Engine => "/woods"
end
```

Run `bundle exec rake woods:extract`, then open `/woods`.

## Configuration

Everything is read at request time, so a host initializer can run after the
engine loads:

```ruby
# config/initializers/woods_map.rb
if defined?(WoodsMap)
  WoodsMap.configure do |config|
    config.index_dir = Rails.root.join("tmp/woods")   # where woods:extract publishes
    # Pick one or more remote access policies (loopback-only if none are set):
    config.authorize = ->(request) { request.env["warden"]&.user&.admin? }
    # config.basic_auth = ENV["WOODS_MAP_BASIC_AUTH"]         # "user:password", { username:, password: }, or ["user", "pass"]
    # config.allowed_cidrs = ENV.fetch("WOODS_MAP_ALLOWED_CIDRS", "").split(",") # or set WOODS_MAP_ALLOWED_CIDRS env directly
    # config.allowed_origins = ["https://map.example.com"]    # or WOODS_MAP_ALLOWED_ORIGINS
    # config.token = ENV["WOODS_MAP_TOKEN"]                   # bearer header + signed cookie
    # config.session_ttl = 14.days                            # token cookie lifetime (default 14 days; nil = browser session)
  end
end
```

- **Fail-closed beyond loopback:** without any remote access policy configured
  (`config.authorize`, `WOODS_MAP_BASIC_AUTH`, `WOODS_MAP_ALLOWED_CIDRS`, or
  `WOODS_MAP_TOKEN`), the map serves loopback requests with a loopback `Host`
  only and logs one warning at boot; any other request gets a 403 page that
  carries no index data.
- **Host app authorization (`config.authorize`):** runs before any credential
  check and can refuse with 403 on its own. When `token`, `basic_auth`, and
  `require_token` are unset, a truthy result admits non-loopback requests
  directly; when combined with `token` or `basic_auth`, both must pass.
- **HTTP Basic (`config.basic_auth` / `WOODS_MAP_BASIC_AUTH`):** accepts
  `"user:password"`, `{ username:, password: }`, or `["user", "pass"]`,
  compared in constant time (`401` with `WWW-Authenticate: Basic`).
- **Private networks (`config.allowed_cidrs` / `WOODS_MAP_ALLOWED_CIDRS`):**
  allows trusted IP/CIDR ranges (such as Tailscale, WireGuard, or Docker
  bridges) without a token when paired with a trusted `Host` in
  `config.allowed_origins` / `WOODS_MAP_ALLOWED_ORIGINS`.
- **Bearer token & persistent cookie (`config.token` / `WOODS_MAP_TOKEN`):**
  open `/woods?token=…` once, or paste the token into `/woods/session/new`
  (deep links return to their original path after sign-in). The token becomes a
  signed, `HttpOnly`, `SameSite=Lax` cookie (`Secure` on HTTPS) holding its
  SHA-256 digest and lasting `config.session_ttl` (14 days by default; set to
  `nil` for a browser-session cookie). API clients send
  `Authorization: Bearer …`.
- `config.require_token = true` refuses unauthenticated loopback requests too
  and requires a token even when `authorize`, `basic_auth`, or `allowed_cidrs`
  is set.
- Every engine response carries a strict Content-Security-Policy; search,
  the palette, graph JSON, impact, and `.mmd`/`.md` exports are rate limited
  per client; writes must come from the map's own origin (or an entry in
  `config.allowed_origins` / `WOODS_MAP_ALLOWED_ORIGINS`). See
  [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) for remote auth methods,
  `config.authorize` with Devise or an SSO header, reverse proxies, the
  host-policy interaction and streaming, and
  [docs/THREAT_MODEL.md](docs/THREAT_MODEL.md) for what the map exposes and
  how each threat is met.

### The guide (optional)

The guide is a RubyLLM agent docked beside every page. It answers through the
Woods Index MCP server, using only its read-only tools. It is off by default
and needs Ruby 3.2 and `ruby_llm` 2.1 in the host bundle. On an older Ruby,
or without the gem, the bar shows a disabled Guide button with the reason.

```ruby
# Gemfile
gem "ruby_llm", "~> 2.1"

# config/initializers/woods_map.rb
RubyLLM.configure { |c| c.anthropic_api_key = ENV["ANTHROPIC_API_KEY"] }   # any RubyLLM provider
WoodsMap.configure do |config|
  config.guide_enabled = true
  config.guide_chat_options = { model: "your-model" }  # optional; RubyLLM's default otherwise
  # config.guide_mcp_url = "https://mcp.example.com/" # a woods-mcp-http instead of stdio
  # config.guide_mcp_token = ENV["WOODS_MCP_HTTP_TOKEN"]
  # Limits: guide_tool_calls (12 per answer), guide_turns (10), guide_seconds (120),
  # guide_token_budget (60_000 per browser session). Conversations are written
  # under <index_dir>/explorer/chats unless guide_chats_dir says otherwise.
  # Index MCP servers kept alive: guide_mcp_servers (2 per process; 0 starts one
  # per answer), guide_mcp_idle_seconds (600), guide_mcp_wait_seconds (10).
  # guide_heartbeat_seconds (15): an SSE comment on a quiet stream, for proxies.
end
```

By default the guide runs `bundle exec woods-mcp <index_dir>` over stdio
(`config.guide_mcp_command` overrides the command). It keeps up to
`guide_mcp_servers` of those processes alive per Ruby process and lends one to
each answer, so only the first answer pays the start-up (about 2 s). A new
generation, an answer that fails or is stopped, and an idle server past
`guide_mcp_idle_seconds` each stop the server; the rest stop at exit. Its action
prompts live in `lib/woods_map/guide/prompts/`. A host overrides one with
`config/woods_map/prompts/<action>.md`. The panel streams with server-sent
events, so proxies must not buffer `/woods/guide/questions/*/stream`.

## Pages

Press `?` or use the primary bar's help button for contextual shortcuts
([keyboard help contract](docs/design/notes/keyboard-help.md)). Press `,` (or
open *Display & accessibility*) to change theme (Coop at Night, Night Violet,
High contrast AAA, Daylight, or Match system), colour-vision safe colours,
link underlines, text size, reading comfort spacing, or motion (`Shift+,`
resets to defaults).

- `/woods`: Home / Explore landing page (search, workflow cards, connected
  hubs, unit-type chips, and generation/freshness/host status).
- `/woods/units`: indexed units grouped and filterable by type; `/woods/files/*path`
  shows indexed file ownership.
- `/woods/search?q=…&in=name|code|path`: name, full-text and path search over
  the pinned generation, with type filters (the top bar preserves the active
  mode and type filters when refining a query); `/` on any page opens the
  palette.
- `/woods/units/:type/*identifier`: a unit's Code tab (`File only` or `With
  concerns` lens, marginalia, outline, callers, peek `p`, and references linked
  with their confidence).
- Jobs, mailers, templates, concerns, serializers and tables show
  [type-specific facts](docs/design/notes/published-type-facts.md) from
  published metadata, with missing values explicitly marked.
- `…/routes`, `…/schema`, `…/lifecycle?event=`, `…/graph`, `…/history`: the
  tabs a type has (models: schema, lifecycle, graph and history; tables: schema
  and graph; controllers: routes, request flow, lifecycle, graph and history;
  mailers: request flow, lifecycle, graph and history; jobs: lifecycle, graph
  and history; everything else: graph and history).
- `…/passage?action_name=`: **Request flow** for a controller or mailer action
  (`request → filters → action → templates → response`), with the filter matrix,
  callback ladder, and severity-coded warnings (unset `@variable`, permitted-param
  writer mismatches, unused partial locals, and flow errors). Declared facts
  only: what the index does not publish is named, never guessed.
- `/woods/landscape`: architectural overview leading with codebase structure
  (**Components** with a quick unit-type browse bar, **Hotspots** with a 3×2
  risk summary and side-by-side quadrant/ranked table, and **Domains**), with
  runtime & boundary views (**Containers**, **Context**, and **Status**) as
  secondary tabs.
- `/woods/erd`: **Schema** explorer across `database_table` units chunked at
  the ER budget, with cross-group links and schema findings.
- `/woods/graph` and `/woods/graph/neighbourhood?centre=User&type=model`:
  interactive Cytoscape butterfly explorer (with flow overlay, commit timeline,
  and change-reach tint) and bounded typed graph JSON
  ([query and response contract](docs/design/notes/neighbourhood-json.md)).
- `/woods/impact?focus=User,PostsController&depth=2`: the blast radius of a
  planned change, with the risks, tests and unknowns one generation proves;
  `&lens=risks|flows|tests|unknown` picks the tab, `&show=no_tests|no_views`,
  `&types=` and `&via=` filter. A range (`?from=&to=`) compares retained
  generations through `woods:impact` (W-12).
- `/woods/history`: cross-unit commit timeline and co-change view.
- `/woods/trail`: cross-process flow explorer leading with a risk-summary strip
  and **Lanes**, followed by severity-coded **Warnings**, **Steps**, reading
  walkthrough, and **Pinboard** (with browser-local notes and clipboard handoff
  summary).

Every read goes through one generation pinned for the request; the page says
which (`gen N`) and whether the working tree has drifted from it.

## Guidelines page

`/woods/guidelines` renders the component boards of the design (tokens,
tables, navigation, diagrams, chrome) and interactive theme/colour-vision
previews from the engine's own partials, so the design and the engine cannot
drift. Diagram legends follow the
[Diagram Legend Standard](docs/design/LEGEND_STANDARD.md). Views compose pages
from `app/views/woods_map/shared/` (the frame) and
`app/views/woods_map/components/` and never hard-code a colour or a size:
everything comes from the token sheet.

## Principles

- Reads the published index only; no live database, no runtime reflection.
- CI tests Ruby 3.0, 3.2 and 3.4 with the newest Rails allowed by each
  bundle resolution. Other Rails/Ruby combinations are not exercised by CI.
  The gemspec floors remain Ruby 3.0 and railties 6.0; those floors are not a
  claim that every supported combination has been tested.
- No build step: every JavaScript library is vendored and served by the engine.
- Read-only, loopback by default, fail-closed remote auth (`config.authorize`,
  HTTP Basic, private CIDR, or bearer token) plus origin guard elsewhere.

## License

MIT. See [LICENSE.txt](LICENSE.txt).
