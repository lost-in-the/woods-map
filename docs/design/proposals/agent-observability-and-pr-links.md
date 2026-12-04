# Backlog Proposal: Agent Observable Links, PR Review Integration & MCP Parity

**Status:** Backlog / Tracking Draft (ready for Linear import)
**Date:** 2026-12-01
**Scope:** Woods Map + Woods MCP (`woods-mcp`) review workflows

---

## Epic 1: Quick Observable Links for Coding Agents

### Goal
Give coding agents a fast, deterministic way to emit clickable Woods Map links to the exact changes, blast radius, and request flows they just touched — so humans can verify agent work visually in one click instead of reading walls of prose or hunting through files.

### Why this is easy to ship first
Woods Map is already URL-addressable and stateless (every board, focus unit, diff comparison, and filter lives in the URL):

| What the agent wants to show | Woods Map URL pattern |
|---|---|
| Changed unit code (at a specific line) | `/woods/units/:type/:identifier#L42` |
| Unit diff vs previous generation | `/woods/units/:type/:identifier?since=gen:1` |
| Two-generation impact triage & candidate tests | `/woods/impact?from=gen:1&to=gen:2` |
| Request flow warnings (params, filters, `@ivars`) | `/woods/units/controller/:identifier/passage?action_name=:action` |
| Focused Schema ERD table & missing-FK findings | `/woods/erd?focus=:table_name` |
| Pinned multi-unit walkthrough board | `/woods/trail?entry=:entry&pin[]=:type::id` |
| Unit dependency neighborhood | `/woods/graph?centre=:identifier&type=:type&depth=1` |

### Proposed Deliverables (Linear Issues)
1. **Configure public base URL (`WOODS_MAP_BASE_URL`)**
   - Support local (`http://localhost:3000/woods`), Tailscale (`http://<host>.ts.net:4680/woods`), or hosted URLs via environment variable / config.
2. **CLI / Rake link builder (`bin/rails woods_map:links` or `woods-map-links`)**
   - Accepts changed file paths (or defaults to `git diff --name-only HEAD`), resolves them to typed Woods units in the current published generation, and outputs a compact Markdown list of deep links (Impact overview, changed unit diffs, any Request flow or Schema warnings, and a pre-pinned Trail board).
3. **Optional MCP helper (`map_links` tool or `woods_status.map_url`)**
   - When `WOODS_MAP_BASE_URL` is configured in the MCP environment, `woods-mcp` can append ready-to-open Woods Map URLs to `lookup`, `diagram`, `trace_flow`, and change-impact responses without requiring the agent to guess URL encoding rules.
4. **Agent skill snippet**
   - Add a short instruction block to the coding-agent plugin skill so agents include a "Verify in Woods Map" link block in their final handoff whenever a Woods Map URL is available.

---

## Epic 2: PR Description Breakdowns, Review Hosting & Automated Code-Review Minions

### Goal
Attach a live Woods Map breakdown (links + Mermaid diagrams + risk summary) to pull requests — cleanly handling concurrent developers, branches not yet on staging, fast builds, and automated code-review agents.

### Core Constraints to Design Around
- **Multi-developer concurrency:** Multiple engineers and agents push branches simultaneously; a single shared checkout cannot switch branches per viewer.
- **Unmerged code not on staging:** Reviewers need to inspect PR branches before merge, against the PR's actual base commit.
- **Fast build time:** Booting Rails and running a full `woods:extract` on every push can be slow on large apps unless incremental extraction and artifact caching are used.
- **Read-only isolation:** Woods Map reads published index directories without booting the host Rails app — that makes serving snapshots cheap and safe!

### Progressive Architecture Tiers

#### Tier 1 — On-Demand Reviewer Spin-Up (Fastest to ship)
- Provide a repeatable prompt/skill (`woods-map-pr-review`) that:
  1. Checks out the PR branch in a temporary git worktree (or uses the author's existing worktree).
  2. Runs incremental extraction against the base branch's cached generation (`gen:base → gen:pr`).
  3. Starts an ephemeral, token-gated Woods Map server bound to the user's Tailscale interface.
  4. Posts (or prints) a compact PR summary block with live links and GitHub-compatible Mermaid diagrams (using Woods Map's existing `Copy PR comment` format).

#### Tier 2 — CI Snapshot Artifacts + Shared Stateless Woods Map Viewer
- **Key insight:** Woods Map does **not** need Rails booted at view time — it only reads static published index directories (`generation.json` + `payloads/`).
- In CI on PR push:
  1. Restore the base branch's cached `tmp/woods/` index.
  2. Run `woods:incremental` for the PR commit (fast: only re-extracts changed files + triggered whole-app extractors).
  3. Upload the resulting lightweight index bundle (base gen + PR gen) to object storage keyed by `<repo>/<pr>/<head_sha>`.
- A single shared, stateless Woods Map server mounts `/pr/:number/:sha/woods/...` (fetching & LRU-caching snapshots on demand) — supporting unlimited concurrent PRs with zero per-PR Rails containers!

#### Tier 3 — Team-Hosted Remote Minion / OpenClaw Multi-Server Architecture
- **Per-user OpenClaw minions:** Each developer has a lightweight managed minion environment on a shared team host (or Tailscale tailnet) whose personal OpenClaw agent maintains their worktree, incremental Woods index, and live Woods Map review server.
- **One global code-review OpenClaw agent:**
  - Triggered by PR open/sync webhooks.
  - Fetches or builds the `(base_gen, head_gen)` index pair in an isolated review workspace.
  - Runs automated blast-radius and structural risk analysis.
  - Posts/updates a single pinned PR comment (`<!-- woods-map-review -->`) containing:
    - Severity-ranked risks (callback changes, schema/FK risks, missing writers, async resilience flags, new dependency cycles).
    - Candidate `bin/rspec` command for affected units.
    - Direct deep links to the live Woods Map PR snapshot (`/impact?from=gen:base&to=gen:head`, focused ERD tables, and Trail boards).

### Open Questions to Resolve Before Tier 2/3 Buildout
- **Auth & access control:** How should a shared PR viewer authenticate team members (Tailscale identity headers, GitHub OAuth / SSO proxy, or signed per-PR tokens)?
- **Retention & storage budget:** How many days/generations of PR snapshots should be retained after a PR merges or closes?
- **Incremental fidelity:** Verify when a PR touches migrations, routes, or initializers that CI runs full extraction (or triggers the right whole-app extractors) so the `base → head` comparison has high coverage.

---

## Epic 3: Woods Map → Woods MCP Signal Gap Analysis

### Problem
Today, automated code-review agents rely on the 16 default `woods-mcp` tools (`woods_status`, `search`, `lookup`, `dependencies`, `dependents`, `path`, `structure`, `trace_flow`, `diagram`, `framework`, `recent_changes`, `graph_analysis`, `domain_clusters`, `pagerank`, `reload`, `codebase_retrieve`).

However, **Woods Map computes several high-signal correctness and risk findings on top of the published index that standard `woods-mcp` does NOT currently surface directly.** Review agents miss these unless they manually reconstruct them across multiple tool calls.

### Findings Available in Woods Map Today vs. Woods MCP

| High-signal finding | Where Woods Map computes it | Currently in `woods-mcp`? | Why a review agent needs it |
|---|---|---|---|
| **Permitted param with no model writer** (`ActiveModel::UnknownAttributeError` risk) | `WoodsMap::PermittedAttributes` (Request flow / Passage) | **No** (raw params & columns exist separately in `lookup`, never cross-checked) | Catches real runtime crashes in controller strong-params edits before merge |
| **Template `@variable` read with no recorded assignment** | `WoodsMap::Passage` (Request flow / Passage) | **No** | Catches `nil` view bugs when refactoring controllers, filters, or partials |
| **Partial local passed but never read** | `WoodsMap::Passage` (Request flow / Passage) | **No** | Catches dead/misspelled local variables during view refactors |
| **Schema integrity checklist** (association without FK, FK without association, unmodelled tables, cross-DB links, ranked `Blocking` vs `Note`) | `WoodsMap::ErdFindings` (Schema / ERD) | **Partial** (raw edges in `graph_analysis`, no synthesized blocking table checklist) | Immediately flags missing DB constraints in migration/model PRs |
| **Lifecycle & async resilience warnings** (missing `retry_on`/`discard_on`, conditional callbacks, dynamic dispatch, cross-process hops) | `WoodsMap::TrailFlags` (Trail) | **No** (`trace_flow` returns raw steps without risk flags) | Catches silent job failure & side-effect hazards in async flows |
| **Two-generation semantic risk triage & candidate test list** (`gen A → gen B` callback side-effect diffs, column diffs, witness paths, `bin/rspec` command, explicit coverage/missing-data accounting) | `WoodsMap::RangeReport` & `WoodsMap::ImpactRisks` (Impact) | **Partial** (`recent_changes` + `dependents` are single-generation only) | Gives the review agent an immediate prioritized checklist + exact test command + honest blind spots |
| **Historical co-change coupling** (units that repeatedly change in the same commits) | `WoodsMap::CoChanges` & `WoodsMap::GraphTimeline` (History / Trail / Graph) | **No** | Warns a reviewer when a PR edits unit A without editing its historically coupled partner B |

### Recommended Next Step (High Leverage)
1. **Extract the pure-Ruby analyzers** (`PermittedAttributes`, `ErdFindings`, `TrailFlags`, `ImpactRisks`, `CoChanges`) into a shared analyzer layer (in `woods` core or a shared gem dependency) so Woods Map and `woods-mcp` never drift.
2. **Expose a compact agent-facing tool** (e.g., `review_audit` or `unit_warnings` in `woods-mcp`, plus optional `WOODS_MAP_BASE_URL` deep links):
   - Input: list of changed units/files (and optional `base_generation`).
   - Output: structured JSON with `blocking` findings, `advisory` warnings, `co_change_reminders`, `candidate_tests`, `coverage_gaps` (what Woods could not check), and optional `map_urls` pointing straight to Woods Map.
3. **Wire the global review agent** to call this single audit tool on every PR review so automated reviews and human Woods Map views share one source of truth.
