# Prototype tooling (snapshot)

- `export.py`: turns a Woods index plus request traces into `data/<app>/data.json` and `source.json`.
  `python3 export.py <woods index dir> <flows.json> <app root> <out dir> <app.json>`
- `flows.rb`: records request and job traces for an app (run inside the app with its gems installed).
- `real_sources.py`: helper used by `export.py` to read method bodies from the app's source.
- `test/test.mjs`, `test/test-app.mjs`: headless checks of every view; pass when they print `ERRORS (0)`.
- `test/nav.mjs`: the text-mode driver usability testers use (`start`, `click N`, `search TEXT`, `back`, `show`).
- `navtest/brief-3dir.txt`: the three-job tester brief (research People, Card change impact, commit review).
- `push-preview.sh`: copies the prototype here, commits and pushes `prototype-preview`.

Paths inside the scripts point at the cloud workspace this was built in; adjust them before reuse.
