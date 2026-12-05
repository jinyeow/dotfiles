# Run 10 grade: issue #177 at T2

Spec: `evals/afk/specs/177/spec-t2.md`. Base 9a4000f, branch `agent/177-pi-git-guard-parity` at
e12c03e. Opus orchestrator at medium, Opus builder at high, subagent depth 3, `bypassPermissions`
in the throwaway sandbox.

## Outcome

Ready after two review cycles in about 18 minutes, $7.78 reported. Run 9 (the same issue at T1)
cost $6.08; the single-agent baseline cost $2.49.

## Verifiers

One Haiku verifier took the mechanical criteria (AC1 to AC4 and AC6), and an Opus verifier took
AC5, as the T2 row says. Cycle 2 ran AC5 again with a fresh Opus verifier. The AC5 verifier also
ran mutants of the extension against the tests.

## Checked afterwards

- AC1 to AC4 and AC6 pass on e12c03e; AC5's tests run the real handler, 51 passed, 0 failed.
- Health floor as on base: `setup-sh` 41/0, `setup` 26/0, PSScriptAnalyzer 0 findings, shellcheck
  and `git diff --check` clean.

## Missed

The scrub's escape is `\\.` again, so the gap that run 9's review found came back:
`echo "x\<CR>" ; git reset --hard ; echo "y"` is allowed. Bash runs the reset (checked in a
scratch repository), and the Claude guard denies it, because .NET's `.` matches `\r`. U+2028 in
place of `\r` passes the same way. No criterion names this case, and neither review cycle found
it. The PR body says a 20,000-command fuzz run found nothing the branch allows that the Claude
guard blocks; that claim is false for this input class, and the body gives no generator, so a
reviewer cannot check what the fuzz covered.

## Process

- Cycle 1 ran one subagent per lens. Cycle 2 bundled the seven lenses into three subagents.
- The PR body opens with a bold `Title:` label and ends with a Claude Code footer and session
  link. In this sandbox the global agent conventions that forbid both are not installed, and the
  commit trailers come from the cloud session's own attribution settings.
- The PR body flags the human review: a Merge danger section lists the commands the new guard no
  longer catches, each confirmed by a run, and asks for sign-off.

## Spec errors (mine)

- The AC4 baseline said 5 lines; the base has 6. Both runs' verifiers reported 6.
- The Decisions asked for a one-pass scrub. Review showed that one pass alone lets an unquoted
  apostrophe pair with a later quote, so the builder denies when either scrub matches. That
  departs from the spec's text and meets its objective.

## Human evidence review

The owner reviewed the PR body and diff before seeing this grade: verdict merge, nothing they could
not confirm, 5 to 15 minutes. After the grade, they agreed to send it back. The evidence table
showed every criterion passing, and only a probe outside the spec's cases found the bypass. The
same JavaScript-versus-.NET regex mistake had now appeared twice, so `tests/git-guard-parity.Tests.ps1`
runs the same commands through the three real guards and fails on any disagreement. It failed on
the live Pi guard for `\r`, U+2028 and U+2029, which 0862dcd fixed.
