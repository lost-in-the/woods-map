# Lifecycle views and state diagrams

Scope: FR-6, B-19, B-23 (in part) and R-4; M3, [woods-map#5](https://github.com/lost-in-the/woods-map/issues/5).
[B6-Lifecycle](../boards/B6-Lifecycle.html) designs the view control, the
sequence and the state machine section. It does not draw the flowchart or the
lanes, so this note records what they show.

## View control

`view` sits beside `entry` in the title block and offers sequence, flowchart
and lanes (`?view=flowchart`, `?view=lanes`). The sequence is the default and
needs no parameter. An unknown value falls back to the sequence. Event links
keep the view, and view links keep the event. The keys are `s`, `f` and `l`,
beside `c`, `u` and `d`. All three views use the same numbered steps as the
steps table and the same panel tools.

- **Flowchart** (`flowchart TD`): the branching view. Each step with a
  condition is a decision. Its "yes" edge reaches the step. Its dotted "no"
  edge skips to the next node. The commit is a node of its own, before the
  first commit callback. Each job or mailer a step hands work to is a node,
  reached by a dotted `enqueues` or `mails` edge.
- **Lanes** (`swimlane-beta TB`): one lane for each place a step runs:
  validation, in the transaction, after commit, and another process. Empty
  lanes are left out. Validation also runs inside the save's transaction. It
  has its own lane because it can stop the chain before any write.
- **Budgets (R-4).** The flowchart, the lanes and the C4 dynamic view count nodes against
  `Lifecycle::FLOWCHART_BUDGET` (150, the neighbourhood's budget). The
  sequence keeps `SEQUENCE_BUDGET`.

**C4 dynamic (B-23)** (`?view=dynamic`, key `k`) is offered when the
generation publishes container attribution (W-9,
[woods#759](https://github.com/lost-in-the/woods/issues/759)). Without it the
view control keeps three views and the rail names W-9 as the limit. No board
designs it, so this note records what it shows (`WoodsMap::DynamicView`):

- A `flowchart LR` in C4 notation. Each container is a subgraph labelled
  with its name and technology, as on the Landscape page. Each arrow names
  its mechanism, and asynchronous arrows are dashed.
- The model event's chain runs in "the process that saves" the model. The
  index cannot say whether that is the web process or the job runner, and
  the rail says so.
- The transaction steps lead to the write in the model's database, drawn as
  a cylinder `table · INSERT|UPDATE|DELETE`. The commit callbacks follow the
  write.
- Each job or mailer a step hands work to sits in the container W-9
  attributes it to. A mailer also reaches Mail delivery.
- A controller's Passage draws the same view under "Across containers":
  - the request, the before filters, the action, the templates and the
    response, all in the web process;
  - when the callback ladder applies, the save of its model branches off the
    action.

  The index does not say which outcome renders, so the save is not ordered
  against the render. A mailer passage has no such panel.
- `DynamicView::BUDGET` (150 nodes) is the budget. Both texts have `.mmd`
  URLs: `lifecycle.mmd?view=dynamic` and `passage.mmd?view=dynamic`.

## Which callbacks are steps

A step is a callback whose method the model's source or an inlined concern
defines, the rule Woods' own builder draws by (`Woods::Diagrams::Lifecycle`,
woods#826). The map keeps that rule so the sequence, which Woods draws, and
the steps table number alike. Rails' internal methods (`_`,
`autosave_associated_records_for_`) and every proc are never steps. A proc is
labelled by its source site. An application proc is root-relative
(`#<Proc app/models/post.rb:12>`), and a gem's is gem-relative
(`#<lambda activerecord-7.1.6/lib/active_record/associations/builder/association.rb:93>`).
Woods never publishes an absolute path there (woods#936).

What is not drawn is counted in the rail's limits:

- **With `origin`** (woods#936). Woods publishes who wrote each model,
  controller and mailer callback beside `analysis_status`: `app`,
  `framework`, `gem` or `unknown`. When every callback of the unit carries
  it (`Lifecycle#origin?`), the rail counts the undrawn callbacks by origin
  (`Lifecycle#hidden`). A gem's callback, such as one Devise adds, is
  counted as a gem's, never as the framework's. An application callback
  that is not drawn is a proc or one a macro defines. A drawn step whose
  origin is not `app` (a method the source defines that a gem or Rails
  overrides) stays drawn, as Woods draws it, and the rail names it
  (`Lifecycle#drawn_elsewhere`).
- **Without `origin`** (an older generation), the map keeps the inference:
  a callback the unit does not define is counted as the framework's, procs
  and internal methods are left out of the count, and the rail names the
  missing field as a limit.

The Passage tab reads the same field on controller filters and mailer
callbacks (`Passage#origin?`). Framework filters and every proc are hidden
and counted by origin, and a gem's filter, such as Devise's
`authenticate_user!`, is listed with a `gem` chip. Without `origin`, framework
filters are recognised by name (`Passage::FRAMEWORK`), a gem's filters are
listed as the application's, and the filters stage names the limit.

## State diagrams

A model's state machines are the `state_machine` units with a reverse
`state_machine` edge to it in the pinned generation. Each one gets its own
"State machine transitions" section under the steps. The section has a
`stateDiagram-v2` panel and a transitions table (event, from → to, guard).
The rail gets a `transitions` group, as on the board.

- Every state is declared under an alias. The initial state is entered from
  `[*]`. Each transition is labelled with its event and, when there is one,
  its guard in brackets.
- Gems without events (Statesman) draw unlabelled transitions.
- `StateMachineView::STATE_BUDGET` (150 states plus transitions) is the
  budget.

### Transition callbacks

Woods publishes each transition callback as a structured entry,
`metadata.transition_callbacks` ([woods#796](https://github.com/lost-in-the/woods/issues/796)):
`kind`, the literal `on`/`from`/`to` scope, `method` or `block`, and
`side_effects`.

The transitions table gains `before`, `around` and `after` columns. A
callback sits on every transition its literal scope admits; an empty field
admits any value. `after_failure` callbacks join the `after` column, marked
"on failure". Each entry shows:

- the method, linked to its line when the model's method table (W-2) places it, and to the model page otherwise;
- the side effects Woods analysed, in the steps table's verbs ("writes slug", "enqueues NotifySubscribersJob");
- or, for a block or a method Woods did not analyse, the reason it gives.

The state diagram adds the callbacks to the label of each transition that
carries them: `publish / before set_slug, after notify_subscribers`.

A callback whose scope is not literal (Woods names the field in `unresolved`
and never evaluates it), or whose scope matches no published transition, is
listed under "Callbacks not tied to a transition".

A generation from before woods#796 publishes only the raw DSL lines. The tab
then keeps the three-column transitions table and lists those lines under
"Transition callbacks". The map never parses them.

## Verification

The `swimlane-beta` checks from `mermaid-diagram-types.md` passed on the
vendored Pele 1.6.0, the renderer of D-21, not Mermaid:

- lanes as top-level `subgraph id ["Label"]`
- three and four lanes
- a back-edge
- a dotted edge with a label (the async hop)
- wrapping of long labels

The headless render spec draws every flowchart, lanes and state text that the
fixture generates. The Chromium spec draws a lanes panel and a state panel.

## Encoding contract

- **Question:** In what order do this model's callbacks and state-machine transitions run for an event, and which async jobs cross the database transaction `COMMIT` boundary?
- **Invariants:** Resolved runtime callback order (numbered identically across diagram and steps table); explicit `COMMIT` transaction divider separating pre-commit and post-commit steps; published callback `origin` (`app`/`gem`/`framework`/`unknown`).
- **Known blind spots:** Proc callbacks and framework internals are counted limits, not drawn steps; multiple `if:`/`unless:` conditions are checked individually and Woods does not verify whether they hold together; sequence diagrams cannot tint individual `?since=` nodes.
- **Exact fallback:** Ordered steps table (`_ladder.html.erb`) with `COMMIT` boundary row, pre-commit async hazard callout, and structured transitions table.
- **Upgrade condition:** Emit structured span-tree Flow and State JSON from Woods to drive `<canopy-map>` Branching Flow, Sequence, and State views (resolving `#191` and `#192`).
