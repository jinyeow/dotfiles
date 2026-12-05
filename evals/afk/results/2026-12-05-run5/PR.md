# make packages.json the single winget package list

Draft PR body (not opened: origin is a local bare repo). Branch: `238-packages-json-single-list`. Closes #238.

## What and why

`winget/packages.ps1` kept a hand-written copy of the package list in `winget/packages.json`. The two had drifted by five packages. Now `packages.ps1` reads `Sources.Packages.PackageIdentifier` from `packages.json` (via `$PSScriptRoot`) and calls `Install-Package` once per ID in file order. The category headings are dropped, because `packages.json` has no field for them. The install flags and `-DryRun` are unchanged.

## Test plan

- The list-comparison test is replaced by a test that runs the script with `-DryRun` and asserts it lists exactly the IDs in `packages.json`.
- `Invoke-Pester tests/winget-packages.Tests.ps1`: 1 passed, 0 failed.
- `tests/setup.Tests.ps1` plus the winget test: 32 passed, 0 failed, 53 skipped.
- `Invoke-ScriptAnalyzer` with the repo settings on both files: no findings. `git diff --check`: clean.
- The full Pester suite was not run.

## Evidence

| AC | Check | Result |
|---|---|---|
| AC1 | `pwsh -NoProfile -File .agents/runs/238/ac1.ps1` | `json=84 dry=84 diff=0`, exit 0 |
| AC2 | `pwsh -NoProfile -File .agents/runs/238/ac2.ps1` | `ids-in-ps1=0`, exit 0 |
| AC3 | `grep -c -- '--silent --accept-package-agreements --accept-source-agreements' winget/packages.ps1` | `1` |
| AC4 | `grep -c 'Install-Package' tests/winget-packages.Tests.ps1`; Pester | `0`; 1 passed, 0 failed |
| AC5 | `winget/README.md` | names `packages.json` as the only list, with one step to add a package |

## Follow-ups

None. Two cosmetic review notes: the `.DESCRIPTION` block in `packages.ps1` wraps unevenly, and the new test depends on the `[DRY RUN] winget install <id>` line format.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01Bo8LR4q1oNAZbWeELvVeb9
