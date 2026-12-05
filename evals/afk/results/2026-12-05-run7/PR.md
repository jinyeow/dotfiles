# Make packages.json the only winget package list (#238)

## What and why

`winget/packages.ps1` and `winget/packages.json` held the same package list by hand, so every new package had to be added twice and the two had already drifted by five packages. `packages.ps1` now reads `Sources.Packages.PackageIdentifier` from the `packages.json` next to it (`$PSScriptRoot`) and calls the existing `Install-Package` once per ID, in file order. The hand-kept list and the category headings are gone, since `packages.json` has no place for categories. The `winget install` flags, `-DryRun` and `packages.json` itself are unchanged.

## Test plan

- `Invoke-Pester tests/winget-packages.Tests.ps1`: 1 passed, 0 failed. The old list-comparison test is replaced by a test that runs `packages.ps1 -DryRun` and asserts it lists exactly the IDs in `packages.json`, in order.
- `Invoke-ScriptAnalyzer` with the repo settings on `winget/packages.ps1` and the test file: 0 findings.
- `git diff --check`: clean.

## Evidence

| AC | Result | Evidence |
|---|---|---|
| AC1 dry run lists every package once | met | `ac1.ps1` gave `json=84 dry=84 diff=0`, exit 0 |
| AC2 no package ID in `packages.ps1` | met | `ac2.ps1` gave `ids-in-ps1=0`, exit 0 |
| AC3 install flags kept | met | `grep -c` for the flags gave `1` |
| AC4 comparison test gone, dry-run test added | met | `grep -c 'Install-Package'` on the test gave `0`; Pester 1 passed, 0 failed |
| AC5 README describes one list | met | `winget/README.md` names `packages.json` as the only list and gives one add step |

## Review

One review cycle (Standards, Spec, Bugs, Scope, Tests and Docs lenses, then validation). No blocking findings, so no fix cycle ran. Verdict: Ready to merge with comments.

## Follow-ups (non-blocking)

- The empty-list guard `if ($ids.Count -eq 0) { throw ... }` in `packages.ps1` is unreachable: strict mode throws on the missing property first, so the script still fails, only with the default message. It was not in the spec. Drop it or validate explicitly.
- The test would still pass if `packages.json` gained a duplicate ID, because both sides come from the same list. A uniqueness assertion would cover AC1's "once". The file has no duplicates today.
- The reworded `.DESCRIPTION` in `packages.ps1` wraps unevenly (second line about 96 characters).

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01Bo8LR4q1oNAZbWeELvVeb9
