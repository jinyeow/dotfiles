# Draft PR: make packages.json the single winget package list (#238)

Draft. Branch: `afk-238-packages-json`.

## What and why

`winget/packages.ps1` and `winget/packages.json` held the same package list by hand, and they had already drifted by five packages. `packages.ps1` now reads `Sources.Packages.PackageIdentifier` from the `packages.json` next to it (`$PSScriptRoot`). It calls the unchanged `Install-Package` once per ID, in file order. The category headings are dropped, because `packages.json` has no field for them. Adding a package now means editing `packages.json` only.

## Test plan

- `pwsh -NoProfile -File .agents/runs/238/ac1.ps1` and `ac2.ps1`
- `Invoke-Pester tests/winget-packages.Tests.ps1`
- `Invoke-ScriptAnalyzer` with `PSScriptAnalyzerSettings.psd1` on `winget/packages.ps1` and the test file
- `git diff --check`

## Evidence

| AC | Evidence | Result |
|---|---|---|
| AC1 | ac1.ps1 → `json=84 dry=84 diff=0`, exit 0 | pass |
| AC2 | ac2.ps1 → `ids-in-ps1=0`, exit 0 | pass |
| AC3 | grep for the install flags in `packages.ps1` → `1` | pass |
| AC4 | `grep -c Install-Package` on the test → `0`; Pester 1 passed, 0 failed (new dry-run test) | pass |
| AC5 | `winget/README.md` names `packages.json` as the only list and gives one step to add a package | pass |

Health floor: no ScriptAnalyzer findings. `git diff --check` is clean.

## Follow-ups

- The builder's full-suite run (`Invoke-Pester tests`) gave 1214 passed and 2 failed. Both failures are in tests this change doesn't touch (`Add-StagingNote` piped formatting and the `TestSafety` "refuses an ancestor of home" guard). They are probably Linux-sandbox artifacts, but nobody ran the suite on `main` to confirm. Check them on Windows or on `main`.
- The first commit alone leaves the old comparison test failing. The second commit replaces it, so the branch is green only at the tip.
- The builder reviewed the 3-file diff itself, not with the multi-lens `code-review`. That fits T0, but the reviewer should know.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01Bo8LR4q1oNAZbWeELvVeb9
