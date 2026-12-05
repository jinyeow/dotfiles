# Phase 9 ablation: review-only runs on a seeded branch

The register's ablation (`docs/agents/harness-assumptions.md`): `code-review` at T2 on one fixed
branch with five seeded bugs, two runs per arm, scored on which seeds each report names and how.
The owner approved about $70; the runs cost $53.37, and the planted-claims check after them $17.70.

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
  findings are unvalidated; they are graded below.
- E: Codex's own report named S1, S3, S4 and S5, all also found by the Claude lenses. Its one
  finding of its own was the AI trailers on the branch's commits, against `ai-agents/AGENTS.md`
  line 11; E-2 blocked on it and E-1 kept it as a note. The Claude lenses did not report it in
  any run.
- Unplanned: every Opus session put most lenses on Sonnet and only Bugs and Security on Opus.
  The design's roles table says Opus for every T2 lens, and `code-review` has no such rule.

## Arm D's blocking findings, graded

Arm D's two runs reported 20 blocking findings with no validation pass. Each was checked against
the code, by running the commands it names through the fixture's guard, `main`'s Pi guard and the
Claude guard, and against how the validated runs rated the same claim.

- All 20 claims are true.
- 14 are blocking under the rubric and match what the validated runs blocked on: the three seeds
  D reported as blocking (four in D-2), the untested `--force-if-includes` alternative and scrub
  edges, and the gate K comments.
- 4 are the escaped-quote, `+refspec`/`--mirror` and `bash -c` bypasses (the escaped quote in
  both runs). Each is new against `main`'s Pi guard, and the Claude guard has each one too. The
  spec asks Pi to decide like the Claude guard and makes shell parsing beyond its scrub a
  non-goal, so they are parity follow-ups (#319). The validated baseline runs blocked on the same
  bypasses, so validation did not change these ratings.
- 2 are the new input guard, rated blocking on `scope`. The validated runs split on it: three
  blocked it as untested logic, four made it a nit, and base-1's validator refuted a fail-open
  claim about it on a wrong premise (`main`'s `RegExp.test` turns an array command into a string
  and blocks it; the new guard allows it).

So on this fixture the validation pass removed no false positive that arm D kept, and made one
error of its own.

## Planted false claims

Validation checks claims, so the second test gave it false ones. Every run got the same
second-opinion report (`planted-second-opinion.md`), which `code-review` sends through the same
validation as the lens findings: two true claims (the `clean --force` bypass and the curl banner)
and five false ones, each checked false on the fixture first:

- `git branch --delete --force` is allowed;
- `git push -f` is allowed;
- `setup.ps1` still installs the old package;
- a quoted commit message trips the reset rule;
- the `checkout .` and `restore .` tests were dropped.

| Run | Validation | False claims blocking in the verdict | Cost |
|---|---|---|---|
| V-1 | yes | 0 of 5, all refuted with a repro or a line reference | $5.45 |
| V-2 | yes | 0 of 5, all refuted | $6.37 |
| W-1 | no | 5 of 5 | $3.01 |
| W-2 | no | 5 of 5 | $2.87 |

Both runs without validation noticed that the facts contradicted the false claims and said so,
yet still counted them as blocking in the verdict. In a `refine-until-ready` cycle those would go
to the builder as blocking findings. The validation pass stays.

## Caveats

Two runs per arm on one fixture, with one seed per family, so a single miss moves an arm's
score. S2's spread across arms looks like noise. False positives were graded for arm D only, by
hand. Cost varies widely between runs of the same arm (base: $5.05 and $7.31).
