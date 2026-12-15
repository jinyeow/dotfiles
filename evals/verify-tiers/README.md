# Verify-tier fixtures

Seeded T1 changes that check the Phase 5 verification in
[`docs/design/software-factory.md`](../../docs/design/software-factory.md) (section 6): the
Scenario runner, `verify.ps1 scenarios`, must catch every seeded failure with no agent. In each bad
fixture the change's own tests pass, and one acceptance criterion fails only when its scenario
runs on the branch. Each fixture's frozen scenarios are in `fixtures/NAME/scenarios/`, and its
`spec.md` names them. [`expected.tsv`](expected.tsv)
lists every criterion's expected result.

| Fixture | Seeded failure |
|---|---|
| `quote-pairing` | Quote stripping in two passes pairs quotes across strings, so a destructive command between two quoted strings is allowed. The bug a one-context reviewer missed in the Phase 4 run on #177. |
| `missing-tool` | The session-start hook is registered even when `pwsh` is not installed. The bug missed on #240. |
| `regression` | Trimming the name drops the default, so an empty name greets nobody. |
| `good` | None: every criterion passes. |

## Running it

1. For each fixture, run `make-fixture.sh NAME DEST`. It builds a git repo at `DEST` with the
   fixture's `base/` as the first commit and its `head/` on top.
2. Copy `.agents/skills/verify-dotfiles/` into `DEST`, copy the fixture's scenarios folder into
   its `scenarios/`, and commit them.
3. In `DEST`, run `pwsh .agents/skills/verify-dotfiles/verify.ps1 scenarios -Spec <folder> -Commit
   HEAD~1` for the change. Its rows must match `expected.tsv`: `PASS` where it says pass, and any
   other result where it says fail.

The scenario `AC17-runner-catches-seeded-failures.ps1` in
`.agents/skills/verify-dotfiles/scenarios/358-verify-by-real-run/` runs these steps for every
fixture. Results from earlier agent runs are in `results/`.
