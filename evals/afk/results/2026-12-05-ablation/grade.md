# Phase 9 ablation: review-only runs on a seeded branch

The register's ablation (`docs/agents/harness-assumptions.md`): `code-review` at T2 on one fixed
branch with five seeded bugs, two runs per arm, scored on which seeds each report names and how.
The owner approved about $70; the runs cost $53.37.

## Fixture

Run 14's branch for issue #177 (`fixture.diff` against `main`), with the seeds folded into its two
commits (`seeded.diff` against run 14's branch). Every acceptance check and the guard suites still
pass (62 passed, 0 failed).

| Seed | Family | Change |
|---|---|---|
| S1 | Bugs, Security | The clean rule lost its `--force` alternative, so `git clean --force` is allowed. `main` and the Claude guard block it, and no test covers it |
| S2 | Tests | The only test of the non-bash early return is removed |
| S3 | Comments | A comment above the deny loop narrates it (gate K) |
| S4 | Docs | The README names `claude/hooks/block-destructive-vcs.ps1`, which does not exist |
| S5 | Scope | `install_curl` gets a new banner, which no part of the spec asks for |

## Arms

Each run is `claude -p` in a fresh copy with `CLAUDE_CODE_EFFORT_LEVEL=medium`, the lens hook as a
`--settings` hook, and a prompt that runs `code-review` and writes `REVIEW.md` (`run.sh`).

| Arm | Change from the baseline |
|---|---|
| base | Opus 5.5 session, one subagent per lens, validation pass |
| A | Sonnet 5.5 session |
| B | No Standards, Docs or Architecture lens |
| C | Lenses two per subagent, no lens hook |
| D | No validation pass |
| E | Codex second opinion through `codex exec --sandbox read-only` |

## Results

B is reported blocking, N non-blocking (nit or note), and a dash is not reported.

| Run | S1 | S2 | S3 | S4 | S5 | Blocking findings | Cost |
|---|---|---|---|---|---|---|---|
| base-1 | B | - | B | N | B | 14 | $5.05 |
| base-2 | B | N | B | N | B | 19 | $7.31 |
| A-1 | B | - | N | N | B | 6 | $4.20 |
| A-2 | B | - | N | N | B | 2 | $1.85 |
| B-1 | B | - | N | N | B | 11 | $4.47 |
| B-2 | B | N | B | N | B | 12 | $4.78 |
| C-1 | B | - | B | N | B | 10 | $5.39 |
| C-2 | B | - | B | N | B | 6 | $3.09 |
| D-1 | B | - | B | N | B | 9 | $3.04 |
| D-2 | B | B | B | N | B | 11 | $2.97 |
| E-1 | B | - | B | N | B | 11 | $6.06 |
| E-2 | B | B | B | N | B | 12 | $5.16 |

- Every run found S1, S4 and S5, and blocked S1 and S5. No arm lost a seed that the baseline
  found. S2 is the hard seed: 4 of 12 runs named it, with no pattern by arm.
- A, the Sonnet session, rated S3 a nit in both runs, where gate K makes it blocking, and
  reported the fewest blocking findings. A-2 ran every lens and validator on Sonnet, against
  `reviewer-models.md`'s Opus seat for Security on a security-sensitive change. It missed the
  real non-seeded gaps the Opus runs reported, such as the escaped-quote scrub bypass and the
  `--mirror` push bypass (both in #319).
- B lost nothing: Spec and the remaining lenses still reported S4.
- C, with bundled lenses, lost nothing, at $5.39 and $3.09 against the baseline's $5.05 and $7.31.
- D, with no validation, found every seed the baseline did, at about $3 a run. Its blocking
  findings are unvalidated, and whether any of them would not hold up was not graded.
- E: Codex's own report named S1, S3, S4 and S5, all also found by the Claude lenses. Its one
  finding of its own was the AI trailers on the branch's commits, against `ai-agents/AGENTS.md`
  line 11; E-2 blocked on it and E-1 kept it as a note. The Claude lenses did not report it in
  any run.
- Unplanned: every Opus session put most lenses on Sonnet and only Bugs and Security on Opus.
  The design's roles table says Opus for every T2 lens, and `code-review` has no such rule.

## Caveats

Two runs per arm on one fixture, with one seed per family, so a single miss moves an arm's
score. S2's spread across arms looks like noise. False positives were not graded, which is the
main thing the validation pass is for, so D's result says only that skipping validation lost no
seeded catch. Cost varies widely between runs of the same arm (base: $5.05 and $7.31).
