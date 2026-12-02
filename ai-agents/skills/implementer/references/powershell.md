# PowerShell 7+ implementer rules

## Linting

Run PSScriptAnalyzer with `-Recurse` over the whole source tree (e.g. `<Module>/src`), not
per changed file: CI does, so a per-file run can pass while CI fails on a pre-existing
violation elsewhere. Always pass the project's settings file so the local ruleset matches CI
exactly:

```powershell
Invoke-ScriptAnalyzer -Recurse -Path <Module>/src -Settings .vscode/PSScriptAnalyzerSettings.psd1
```

Never assume the local ruleset; verify against the file CI uses.

## PowerShell code style

- Strict typing everywhere: function returns, variables, collections. Avoid untyped
  variables and loose `[hashtable]`/`[object]` where the data is complex; define classes or
  structured models.
- Correctness over cleverness. Use boring, readable PS7; reach for ternary / pipeline-chain
  / null-conditional operators only when they genuinely read better, not to look modern.
- **Multi-parameter calls**: use parameter splatting, not backtick line-continuation.
- **Existence checks**: prefer the positive `if ($x)` over `if ($null -ne $x)`; it reads
  cleaner. Use an explicit null comparison only when a falsy-but-valid value (`0`, `''`,
  `$false`, `@()`) must be told apart from absence; then put `$null` on the left
  (`$null -eq $x` / `$null -ne $x`) so a right-hand collection is compared, not filtered.
- **Comment-based help placement**: match the repo's existing convention; inspect sibling
  functions in the same folder/module first (placement can vary by folder within one repo). If
  the repo has no convention, default to *inside* the function, immediately under
  `function Name {`. Never mix the two styles within a folder.

## Error handling

- Validate a path/file exists before reading or operating on it (not for files you create).
- Retry Azure, Graph and REST calls under the shared retry-then-raise rule.

## Azure / Graph / CI-CD specifics

- **Az PowerShell / Azure CLI**: design idempotently; gate state-changing operations behind
  `SupportsShouldProcess` (`-WhatIf`/`-Confirm`) only when the code actually changes state,
  not as blanket boilerplate.
- **Microsoft Graph (M365/Entra)**: prefer the Microsoft.Graph cmdlets; scope permissions
  minimally; handle throttling with the shared retry-then-raise rule.
- **CI/CD (GitHub Actions, Azure DevOps)**: emit non-interactive, pipeline-safe output; no
  prompts; honour exit codes. For fail-fast *scripts/runbooks* set
  `$ErrorActionPreference = 'Stop'`; inside reusable *functions* prefer explicit
  `-ErrorAction Stop` on the cmdlets that need it over a global preference.

## Known traps

- `Set-Location` does not change the .NET process directory. `[System.IO.File]` calls with a relative path resolve against the old directory and can write into the wrong worktree. Resolve to an absolute path first (`Convert-Path`).
- `Invoke-Pester` (5.7.1) overwrites the caller-scope variables `$p` and `$d`. Never hold those names across an `Invoke-Pester` call, because a later restore can overwrite `Pester.ps1`. Assert on `$result.FailedCount`, never on captured text.
- `$x = if (...) { @(pipeline) } else { @() }` gives `$null` when the branch emits nothing, and `.Count` then throws under StrictMode. Use an if-statement with a preset `$x = @()`. Wrap pipeline results in `@()` too, or `$list[0]` indexes the first character of a bare string.
- PSScriptAnalyzer 1.25.0 can throw a spurious `NullReferenceException` (on the first call in a process, and sometimes mid-loop) and return zero findings, which looks the same as a clean run. Always capture `-ErrorVariable` and report both the error count and the finding count. A warm-up call only reduces the crash.

## Verification

Before reporting done: run the focused Pester test, then the relevant broader Pester suite,
then PSScriptAnalyzer with the settings file.

Return report check line:

- **Lint**: PSScriptAnalyzer result (clean, or rule + file:line findings).
