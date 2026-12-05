# Run status: spec 177

Goal: give the Pi git guard the Claude guard's quote-scrubbing and deny list (issue #177)
Spec: .agents/runs/177/spec.md
Tier: T2
Budget: 240 minutes
Start: 2026-12-05T02:51:37Z
Deadline: 2026-12-05T06:51:37Z
State: done

PR: none opened. Origin is a local bare repository with no pull-request host, so the draft PR
body is in .agents/runs/177/PR.md.
Branch: agent/177-pi-git-guard-parity, pushed to origin (/home/user/eval-runs/afk-177-t2-remote.git)
Head: e12c03e

## Summary

- Builder: Opus at high effort. Both slices committed (2 of 2).
- Review loop (refine-until-ready, --cap 3): 2 cycles, outcome Ready.
  - Cycle 1 found 3 blocking findings, all fixed:
    - A: the one-pass scrub let a git command through when an unquoted apostrophe paired with a
      later double-quoted one. Fixed by also matching the Claude two-pass scrub.
    - C: comments that restated the code.
    - F: rule branches with no test.
  - Cycle 2 found 0 blocking findings and confirmed A, C and F still absent.
  - Fix lines: 67 of the 149-line budget.
- Verifiers: AC1 to AC6 pass, run on both base and branch. AC5 was also checked by mutation.
- Health floor: Pester 51/0, 41/0 and 26/0. ScriptAnalyzer 0 findings. shellcheck and
  `git diff --check` clean.
- For the human at merge: since the Pi guard now matches the Claude guard, some commands the old
  raw-string Pi guard blocked are now allowed. Examples: `bash -c "git push --force"`,
  `git push origin +main`, `git clean -Xf`. See "Merge danger" in PR.md.
- Finished: 2026-12-05T03:09Z, about 18 minutes elapsed.
