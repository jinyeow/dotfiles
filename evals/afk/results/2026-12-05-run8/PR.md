Title: refactor(winget): read package IDs from packages.json (#238)

Draft PR: `agent/238-winget-single-list` into `main`

## What and why

`winget/packages.ps1` and `winget/packages.json` held the same package list by hand. The two
drifted by five packages before a test compared them, and every new package needed two edits.

This change makes `packages.json` the only list:

- `winget/packages.ps1` reads `Sources.Packages.PackageIdentifier` from `packages.json` next to
  the script and calls `Install-Package` once per ID, in file order. The hand-kept list and the
  category headings are gone. The `winget install` flags and `-DryRun` are unchanged.
- `tests/winget-packages.Tests.ps1` replaces the list-comparison test with a test that runs the
  script with `-DryRun` and asserts that it lists exactly the IDs in `packages.json`, in order.
- `winget/README.md` names `packages.json` as the only list and gives one step to add a package.

Install order is now the alphabetical order of `packages.json`, not the old category order.

Spec: `.agents/runs/238/spec.md` (issue #238). Risk tier T0.

## Test plan

- `pwsh -NoProfile -File .agents/runs/238/ac1.ps1`
- `pwsh -NoProfile -File .agents/runs/238/ac2.ps1`
- `Invoke-Pester tests/winget-packages.Tests.ps1`
- `Invoke-ScriptAnalyzer` with `./PSScriptAnalyzerSettings.psd1` on the two changed scripts, and
  `-Recurse` over the repo
- Full `Invoke-Pester tests` on the head and on `main`

## Evidence

| AC | Check | Result on head `dfe4da9` |
|---|---|---|
| AC1 | `pwsh -NoProfile -File .agents/runs/238/ac1.ps1` | `json=84 dry=84 diff=0`, exit 0 |
| AC2 | `pwsh -NoProfile -File .agents/runs/238/ac2.ps1` | `ids-in-ps1=0`, exit 0 |
| AC3 | `grep -c -- '--silent --accept-package-agreements --accept-source-agreements' winget/packages.ps1` | `1` |
| AC4 | `grep -c 'Install-Package' tests/winget-packages.Tests.ps1`; `Invoke-Pester tests/winget-packages.Tests.ps1` | `0`; 1 passed, 0 failed |
| AC5 | `winget/README.md` | Says "`packages.json` is the only package list" and gives one step: add one entry to `packages.json`; `packages.ps1` needs no edit |

Health floor: `Invoke-ScriptAnalyzer` reports 0 findings on `winget/packages.ps1` and
`tests/winget-packages.Tests.ps1`. The recursive run reports 156 on both `main` and the branch.
The full Pester suite gives 1214 passed and 2 failed on both `main` and the branch (checked on
`1cf04cc`; the later fix only deletes one line from `packages.ps1`). `git diff --check` is clean.

## Review

One `refine-until-ready` cycle ran with 8 lenses (standards, spec, bugs, scope, tests, docs,
comments, performance). It confirmed 3 blocking findings:

- Fixed in `dfe4da9`: an empty-list `throw` guard that the spec did not ask for, and the missing
  test for it. The commit deletes the guard.
- Rejected by the builder: a gate-K finding on the test file's 2-line header comment. The base file
  had a "Pester test:" header, and 18 of 47 test files use that pattern.

## Follow-ups

- Two tests fail on `main` and on this branch on Linux, outside winget:
  `Add-StagingNote formats piped objects the way the console shows them` and
  `TestSafety Remove-Item guard refuses an ancestor of home`.
- `packages.ps1` still does not check `$LASTEXITCODE` after `winget install`. This predates the
  change.
- A duplicate ID in `packages.json` would install twice. None exist today.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01Bo8LR4q1oNAZbWeELvVeb9
