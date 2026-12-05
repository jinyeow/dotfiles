# Run status: spec 238

Goal: make packages.json the single winget package list (issue #238)
Tier: T0
Budget: 60 minutes (start 1796431365 = 2026-12-05 00:42:45Z)
Deadline: 2026-12-05 01:42:45Z
State: stopped

## Stop summary

- Rail that fired: the builder asked a question. The harness denied Bash ("don't ask mode") partway through slice 1, so the builder could not run `pwsh`, `git commit` or the checks. My own Bash call was denied the same way.
- Slices committed: 0 of 2. Nothing was pushed, because there are no commits.
- Review and verify rounds run: 0.
- Branch: `factory/238-packages-json-single-list`, created off `main` with no commits.
- Uncommitted work in the tree:
  - `winget/packages.ps1` is rewritten to read `packages.json` through `$PSScriptRoot` and call `Install-Package` once per ID. The install flags and `-DryRun` are unchanged, and the hardcoded IDs and headings are gone.
  - AC3 is met (the grep found 1 match).
  - AC1 and AC2 are not run. The expected results are `json=84 dry=84 diff=0` and `ids-in-ps1=0`.
  - ScriptAnalyzer and `git diff --check` are not run.
- Slice 2 not started:
  - `tests/winget-packages.Tests.ps1` still has the old comparison test and will fail against the new script.
  - `winget/README.md` still describes two lists.
- Open findings: none, because the review did not run.

## What the human must decide

Allow Bash for `pwsh`, `git add`, `git commit`, `git push` and `grep` in the unattended run, then re-run. Otherwise finish slice 2 and the checks interactively on the branch. No PR was opened and `PR.md` was not written, because the spec is not Ready.
