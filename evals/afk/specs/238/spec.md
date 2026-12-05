# Spec: make packages.json the single winget package list (issue #238)

## Problem

`winget/packages.ps1` and `winget/packages.json` hold the same package list by hand. They drifted
by five packages before a test was added to compare them, and every new package still has to be
added twice.

## Objective

`winget/packages.ps1` reads its package IDs from `winget/packages.json` and holds no ID of its own,
so adding a package to `packages.json` is the only step.

## Non-goals

- Changing `packages.json`'s format or its package set.
- Changing how `packages.ps1` installs a package (its `winget install` flags, `-DryRun`).
- Touching any other module.

## Door type

`two-way`: a script refactor that a revert undoes.

## Risk tier

`T0`: a small, well-understood refactor of one script and its test.

Budget: 60 minutes.

## Baseline

Run on the base commit. The AC1 and AC2 scripts sit next to this spec, in `.agents/runs/238/`.

- AC1 command → `json=84 dry=84 diff=0` (exit 0)
- AC2 command → `ids-in-ps1=84` (exit 1)
- `grep -c -- '--silent --accept-package-agreements --accept-source-agreements' winget/packages.ps1` → `1`
- `grep -c 'Install-Package' tests/winget-packages.Tests.ps1` → `1`
- `Invoke-Pester tests/winget-packages.Tests.ps1` → 1 passed, 0 failed
- `Invoke-ScriptAnalyzer -Path winget/packages.ps1 -Settings ./PSScriptAnalyzerSettings.psd1` → 0 findings

## Acceptance criteria

| ID | Scenario | Command or surface | Pass condition |
|---|---|---|---|
| AC1 | A dry run lists every package in `packages.json`, once | `pwsh -NoProfile -File .agents/runs/238/ac1.ps1` | exit 0 and `diff=0` |
| AC2 | `packages.ps1` holds no package ID | `pwsh -NoProfile -File .agents/runs/238/ac2.ps1` | exit 0 and `ids-in-ps1=0` |
| AC3 | The install call keeps its flags | `grep -c -- '--silent --accept-package-agreements --accept-source-agreements' winget/packages.ps1` | `1` |
| AC4 | The list-comparison test is gone and a test covers reading `packages.json` | `grep -c 'Install-Package' tests/winget-packages.Tests.ps1`; `Invoke-Pester tests/winget-packages.Tests.ps1` | `0`; at least 1 passed, 0 failed |
| AC5 | The README describes one list | `winget/README.md` | it names `packages.json` as the only list and gives one step to add a package |

## Health floor

`Invoke-ScriptAnalyzer` on `winget/packages.ps1` and `tests/winget-packages.Tests.ps1` with the
repo settings: no new finding. `Invoke-Pester tests/winget-packages.Tests.ps1`: no failure.

## Decisions

- `packages.ps1` reads `Sources.Packages.PackageIdentifier` from `packages.json` next to it
  (`$PSScriptRoot`) and calls its existing install function once per ID, in file order.
- The category headings are dropped: `packages.json` has no place for them, and the winget
  schema has no field for a category.
- Test seam: the script's `-DryRun` output, observed by running the script. The test asserts
  that the dry run lists exactly the IDs in `packages.json`.

## Change plan

1. [behaviour] Read the IDs from packages.json and drop the hand-kept list and headings (AC1, AC2, AC3)
2. [behaviour] Replace the comparison test with a dry-run test, and update the README (AC4, AC5)
