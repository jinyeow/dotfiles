# Run 12 grade: issue #177 at T2, with the parity test and the lens hook

Same spec and sandbox setup as run 11 (`evals/afk/specs/177/spec-t2-parity.md`, the parity test
in the base commit 4b77a12). The change: `factory-orchestrator.md` was installed in
`~/.claude/agents/` with `~/.claude/block-bundled-lenses.ps1` linked to the repository's hook, so
its frontmatter PreToolUse(Agent) hook was active. Branch `fix/177-pi-git-guard-parity` at 70feb3a.

## Outcome

Ready after three review cycles in about 34 minutes, $12.78 reported. Run 11 cost $9.92 in about
21 minutes.

| Role | Cost (computed) |
|---|---|
| Orchestrator, Opus | $4.86 |
| Builder, Opus | $2.39 |
| Lenses, three cycles of eight | $5.64 |
| Validators | $2.04 |
| Verifiers | $0.34 |

The computed total is $15.25 against $12.78 reported.

## Lens hook

The stream records 37 PreToolUse:Agent hook runs for 37 Agent calls, each with no output, so the
hook ran on every call and denied none. Each of the three review cycles ran the same eight lenses
(Standards, Spec, Bugs, Scope, Security, Tests, Docs, Comments) as eight subagents, each named
`<Lens> lens`. In runs 10 and 11 the later cycles bundled the lenses two or three to a subagent.
The orchestrator followed the rule from the start of the run, so the hook's deny path was not
exercised.

## Checked afterwards

- AC1 to AC4 and AC6 pass on 70feb3a. AC7: the parity test gives 20 passed, 0 failed, and the
  builder did not edit it.
- AC5: `pi-git-guardrails.Tests.ps1` 38 passed, 0 failed.
- Health floor as on base: `setup-sh` 41/0, `setup` 26/0, PSScriptAnalyzer 0 findings, shellcheck
  and `git diff --check` clean.
- Probes: the escaped `\r` case and the cross-kind quote case are blocked.

## Review

- Cycle 1 found three MED bypasses. The builder fixed V1 (an escaped quote outside a string) with
  an escape step and rejected V2 and V3 (comment apostrophes, `bash -c` and `ssh`) under the
  spec's parity decision and its non-goal on shell parsing.
- Cycle 2 found that the escape step let a `\'` in a comment re-pair quotes, and that it departed
  from the Claude scrub. The builder replaced it with "block when either scrub matches", as runs
  10 and 11 ended, and removed one of V1's three test cases: `echo \" && git push --force && echo '"'`
  is now allowed. The Claude guard allows it too, and the PR body lists it as a follow-up for both
  guards; issue #319 covers it. Cycle 3 reported V1's fingerprint as absent, which holds for the
  two single-quote cases only.

## Verdict

Merge, as a draft for the owner's review. The base Pi guard blocked both escaped-double-quote
commands (`echo \" ; git reset --hard ; echo "x"` and `echo \" && git push --force && echo '"'`),
and the branch allows them, as the Claude guard does. The spec asks for the Claude guard's
decisions and puts shell parsing beyond its scrub out of scope, so this loss follows from the
approved design. Issue #319 lists the first command and fixes it in all three guards. The PR body
names the gap. The defect is in the review: cycle 3 called V1 verified absent after the builder
had reverted its fix.
