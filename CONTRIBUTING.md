# Contributing to Woods Map

## Scope and prior approval

Read this guide, `README.md`, and `AGENTS.md` before starting. For nontrivial
features, behavior changes, or architectural work, open an issue first and
wait for maintainer agreement on scope before implementing. Small typo,
wording, or documentation fixes can go directly to a focused pull request.
Search existing issues before opening a new one.

Never report suspected vulnerabilities in public issues, pull requests, or
discussions. Use [private vulnerability reporting](https://github.com/lost-in-the/woods-map/security/advisories/new).
Redact secrets, tokens, and personal data from all reports and evidence.

## Work tracking

GitHub issues own active work, acceptance criteria and resolution evidence.
The Woods Development project organizes them. The milestone plan in
`docs/design/plan.md` maps every piece of planned work to an issue and is
updated in the same pull request that changes an issue's scope or state.
Decisions are made in issues labelled `needs-decision` and recorded in
`docs/design/decisions.md`.

## Development setup

Prerequisites are Git, Ruby 3.0 or later and a compatible Bundler. The gem
depends on an unreleased Woods; the Gemfile takes it from a sibling checkout
at `../woods` when present, otherwise from the Woods `main` branch.

```bash
git clone https://github.com/lost-in-the/woods-map.git
cd woods-map
bin/setup
bin/rake spec
bin/rubocop
```

Create a branch from `main`. Keep each pull request to one logical change.
New features follow TDD: a failing spec first. Bug fixes add a regression
spec. Validate anything that touches rendering against a `woods-testbed`
variant with the engine mounted.

## Changelog

Add a file `changelog/<type>_<slug>.md` for every user-visible change. Never
edit `CHANGELOG.md` directly: parallel pull requests would all edit its
Unreleased block and conflict. [changelog/README.md](changelog/README.md)
gives the types and format, and `bin/rake "changelog:fold[<version>]"` folds
the files into `CHANGELOG.md` at release.

## Pull requests

Keep **one problem per PR**. Do not mix unrelated cleanup, drive-by refactors,
or formatting changes into a functional change.

Describe the requirement identifiers the change covers, link the relevant
GitHub milestone issue when applicable, and include the spec and testbed
evidence. Every PR must record the **exact verification commands**, **observed
results**, **environment** (OS, architecture, runtime/tool versions), and
**limitations or untested areas**. State explicitly when a check was not run;
do not present request specs as mounted testbed/browser evidence.
Do not include model identifiers or session links in commits.

Issue and PR templates support human-driven triage and review; they do not
imply automated processing or automatic approval. Maintainer capacity varies;
opening a PR does not promise acceptance or a response timeline.
