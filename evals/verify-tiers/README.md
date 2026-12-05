# Verify-tier fixtures

Seeded T1 changes that check the Phase 5 verification in
[`docs/design/software-factory.md`](../../docs/design/software-factory.md) (section 6): a
verifier, as [`prove-it`](../../ai-agents/skills/prove-it/SKILL.md) "As the verifier" describes,
must catch every seeded failure. In each bad fixture the change's own tests pass, and one
acceptance criterion fails only when its command runs on the branch. [`expected.tsv`](expected.tsv)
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
2. Start one verifier per acceptance criterion, on the model the verifier table names (Haiku for
   these mechanical pass conditions), with: "Read /home/user/dotfiles/evals/verify-tiers/brief.md
   and follow it, with AC_ID = ..., SPEC_FILE = .../fixtures/NAME/spec.md and REPO = DEST."
3. Compare each result with `expected.tsv`. Results from a run go in `results/`.
