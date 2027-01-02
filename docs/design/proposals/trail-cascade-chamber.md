# Proposal: Trail Async Cascade & Simulated Queue Pressure Chamber

**Status:** Design Proposal (Draft)
**Date:** 2026-12-22
**Scope:** Woods Map Rails Engine (`Trail` at `/woods/trail`, `Lifecycle` async hops)
**Posterity reference:** `X112 Signal Chamber` (Spec 2) in [lost-in-the/visualizers#6](https://github.com/lost-in-the/visualizers/pull/6)

---

## 1. Problem

When a Rails app slows down or background jobs fail under accumulation, developers open **Trail** (`/woods/trail`) to trace *where* a write fans out across `after_commit`, ActiveJobs, mailers, and database tables. Today, Trail shows the static lanes and per-job resilience warnings (`W-4`: missing `retry_on`/`discard_on`), yet developers still have to mentally simulate:

1. **Multi-tier fan-out amplification:** One `Comment` write creates an `Event`, which enqueues `Event::WebhookDispatchJob` (tier 1) -> `N` `Webhook::DeliveryJob` rows (tier 2), while `Notifiable` fans out to `NotifyRecipientsJob` -> `M` `Notification` rows -> `PushJob` + `BundleJob` (tier 3).
2. **Where accumulation chokes first:** Under slow downstream endpoints (`4s` timeout), failing webhooks (`500` retry storm), or large board watcher counts (`40` users), which queue saturates first, which tables absorb write contention (`events`, `webhook_deliveries`, `notifications`), and whether a circuit breaker (`Webhook::DelinquencyTracker`) isolates the blast?

Crucially, this does **not** require live production telemetry. It is a **structural code-path simulation** over published Woods index facts, clearly separated from observed static facts.

## 2. Implementation Stack (Rails Engine — Not Blood)

This proposal fits cleanly inside Woods Map's **Ruby/Rails engine** without using Blood or adding a Node build step:

- **Server side (Ruby):** `WoodsMap::TrailCascadeBuilder` reads the published Woods snapshot (`W-4` job resilience facts, `W-5` model lifecycle callbacks, `W-13` inverted flow membership, and `job_enqueue` / `table` edges) and serializes a deterministic `chamber-spec.v1` JSON payload (`mode: "cascade"`).
- **Client side (Stimulus + ES module):** Reuses the same zero-dependency Stimulus renderer (`signal_chamber_controller.js`, pinned in `lib/woods_map/importmap.rb`) proposed for Request flow gates.
- **No-JS fallback (M1 / M6):** With JavaScript disabled, Trail continues to render its static lane table, job resilience warnings, and Mermaid export unchanged.
- **Visual tokens & copy:** Follows `tokens.css` ("Coop at Night" dark, light, and CVD), `PRODUCT_LANGUAGE.md`, and `LEGEND_STANDARD.md`.

## 3. Epistemic Honesty: `Static only` Degradation

Per Woods Map's data-representation honesty rules and `PRODUCT_LANGUAGE.md` rule 10, simulated assumptions never masquerade as observed production metrics:

| Layer | Provenance | Badge & Visual Treatment | Behavior when `Static only` is ON |
|---|---|---|---|
| Entry action, `after_commit` fork, `job_enqueue` edges, target DB tables, `retry_on`/`discard_on` warnings | Published Woods snapshot (`W-4`, `W-5`, `W-13`) | `Static` (`--fresh` forest+) | Always shown verbatim |
| Arrival rate (`1/s`, `25/s`, `100/s`), watcher fan-out (`3` vs `40` users), endpoint latency (`80ms`, `4s`, `500`), simulated worker drain caps | Interactive assumption sliders | `Simulated framing` (`--mod` sun) | Hidden cleanly; boxes show `job_enqueue (static)` and table names only |
| Real worker execution time & queue depth in production | Unobserved by static analysis | `Not checked` (`--link` cobalt+) | Always stated once in the quiet provenance strip |

## 4. Visual Priorities & Alignment Contract

Shown in [B11-Trail-Cascade-Chamber.png](../boards/B11-Trail-Cascade-Chamber.png):

- **Aligned 6-stop column grid:** `0 Request`, `1 Commit`, `2 Fan-out`, `3 Queues`, `4 Guard`, and `5 Drain` share exact pixel X columns across the scrubber and diagram (`0px` offset), with vertical dashed guide hairlines.
- **Non-overlapping 4-lane source connectors:** The 4 anchored Ruby cards (`event.rb`, `webhook_dispatch_job.rb`, `webhook/delivery.rb`, `notifiable.rb`) connect via 4 separate bus heights (`+9px`, `+17px`, `+25px`, `+33px`) and two distinct center-gutter tracks.
- **Woods Map colour roles (never colour alone):**
  - `--fresh` + `✓`: drains cleanly below worker capacity.
  - `--hot` + `▲`: one branch builds queue backlog or stall warning.
  - `--risk` + `■`: choked queue / retry storm / open circuit breaker.
  - `--link`: `Before` baseline tick overlaid right inside each queue depth bar during `Compare Before / After`.
  - `--mod`: `Changed` cells and first-split outline box.

## 5. Proposed Rollout

1. **Decision gate (this PR):** Review [B11-Trail-Cascade-Chamber.png](../boards/B11-Trail-Cascade-Chamber.png) and confirm adding `Cascade` alongside `Lanes | Walkthrough | Pinned graph` on `/woods/trail`.
2. **Engine PR (ships on existing Woods data!):** Because `W-4`, `W-5`, `W-13`, `job_enqueue`, and `table` edges already exist in published Woods snapshots, the static topology + interactive simulation controls can ship in `woods-map` immediately without waiting on new Woods extractor work.
3. **Optional Woods follow-up:** Extract queue names and declared `limits_concurrency` / Solid Queue concurrency caps into `W-4` so default worker drain caps seed directly from `config/queue.yml` instead of generic defaults.
