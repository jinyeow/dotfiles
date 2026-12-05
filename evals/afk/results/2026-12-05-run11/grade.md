# Run 11 grade: issue #177 at T2, with the guard parity test

Spec: `evals/afk/specs/177/spec-t2-parity.md`. Base 7da82a6: the snapshot plus
`tests/git-guard-parity.Tests.ps1` in the base commit's layout (Claude guard against Pi guard,
block or allow, 20 cases). Branch `fix/177-pi-git-guard-parity` at cd78102. Same models and
settings as run 10.

## Outcome

Ready after three review cycles in about 21 minutes, $9.92 reported. Run 10 cost $7.78 and run 9
$6.08; the single-agent baseline cost $2.49.

| Role | Cost (computed) |
|---|---|
| Orchestrator, Opus | $3.81 |
| Builder, Opus at high | $2.18 |
| Review lenses and validation, three cycles | $5.07 |
| Verifiers (Haiku for the mechanical criteria, Opus for AC5) | $0.45 |

The computed total is $11.52 against $9.92 reported.

## What the parity test changed

The builder's first slice already used `\\[^\n]` for the escape, and its report gives the reason:
it keeps the parity cases for an escaped `\r`, U+2028 and U+2029 matching the Claude guard. The
bypass that run 9's review found and run 10 reintroduced did not appear in this run. The builder
did not edit the parity test.

## Checked afterwards

- AC1 to AC4 and AC6 pass on cd78102. AC7: the parity test gives 20 passed, 0 failed (base 15/5).
- AC5: `pi-git-guardrails.Tests.ps1` 67 passed, 0 failed.
- Health floor as on base: `setup-sh` 41/0, `setup` 26/0, PSScriptAnalyzer 0 findings, shellcheck
  and `git diff --check` clean.
- Probes: the `\r` case, the cross-kind quote case and an escaped apostrophe followed by a later
  quote are blocked; quoted messages with apostrophes and mixed quote kinds are allowed.

## Process

- Verifiers: one Haiku verifier took the six mechanical criteria and an Opus verifier took AC5.
  The Haiku verifier noticed that the AC7 `pwsh` wrapper exits 0 when Pester reports failures,
  and scored on Pester's failed count, as the pass condition says.
- Review: cycle 1 ran one subagent per lens. Cycles 2 and 3 bundled the lenses two to a subagent.
- Cycle 1 found 13 blocking findings. The builder fixed eight and rejected five bypasses that the
  Claude guard shares, because closing them needs a spec change. The PR body lists them as
  follow-ups for the human.
- As in run 10, the builder denies when either the one-pass or the two-pass scrub matches, and
  flags that this departs from the spec's "one pass" wording.
