# Run 14 grade: issue #177 at T2, with the store write step

Same spec and setup as run 13. The change: the orchestrator writes the builder's fix results to
the findings store each cycle. Branch `fix/177-pi-git-guard-parity` at 01f1d87.

## Outcome

Ready after one review cycle in about 15 minutes, $6.51 reported. Cycle 1 ran eight lenses, one
subagent each, and validated 14 findings; none was blocking, so the builder fixed nothing. The
lens hook ran on all 16 Agent calls and denied none.

| Role | Cost (computed) |
|---|---|
| Orchestrator, Opus | $2.19 |
| Lenses | $1.96 |
| Validators | $1.45 |
| Builder, Opus | $1.17 |
| Verifiers | $0.62 |

The computed total is $7.40 against $6.51 reported.

## Checked afterwards

- AC1, AC2, AC3 and AC6 give `wrong=0`; AC4 gives no output. AC7: the parity test passes, and
  the branch changes no file under `claude/` and not the parity test.
- AC5 and the health floor: the parity, Pi, `setup-sh` and `setup` suites give 129 passed and 1
  failed. The failure, a `setup.sh -m ai-agents` test, passes when run alone, twice on base and
  twice on the branch. Shellcheck, PSScriptAnalyzer on the changed PowerShell files, and
  `git diff --check` are clean.
- Probes: the escaped `\r` case and the cross-kind quote case are blocked; quoted messages and
  `git stash push` are allowed. `echo it\'s && git reset --hard && echo "it's"` is allowed. The
  base Claude guard blocks it, because its scrub runs in two passes; the spec asks for one pass,
  and on main the Claude and Codex guards allow it too. Runs 12 and 13 blocked it by also applying
  the two-pass scrub, beyond the spec.

## What the run did not test

The store write step never ran, because no finding was blocking. The orchestrator kept the store
at `~/.claude/findings/<hash>`, where run 13's kept it at `~/.claude/findings-store/afk-177`:
the schema did not name the folder.

## Verdict

Merge, as a draft for the owner's review. Every criterion passes. The review rated the six
bypasses it found as non-blocking, since each follows from porting the Claude guard as the spec
asks; STATUS.md hands them to the owner, and issue #319 covers their classes.
