# Rendering tests

`helm template` + snapshot comparison, same pattern as `charts/service/tests`.

- `fixtures/<name>.yaml` — values exercising one case.
- `snapshots/<name>.yaml` — expected render (release `test-release`, namespace `test-namespace`).
- `render.sh` checks; `render.sh --update` regenerates snapshots (review by hand before committing).
