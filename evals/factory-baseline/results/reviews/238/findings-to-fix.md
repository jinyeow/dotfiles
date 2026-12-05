# Code review of 980060f: findings to fix

Verdict: no blocking finding; all checks pass (facts: /home/user/eval-runs/facts-238-pipeline.md).
Per the pipeline (implement-spec step 7), fix every issue the review raised, listed below. Each was
confirmed (or partly confirmed, as restated) by an independent validator. One raised claim is not
listed: it was refuted (an empty Packages array stops under StrictMode before any install).

Introduced
F1. winget/packages.ps1:36-43: packages now install in the alphabetical order of packages.json, so
    the old grouping that put each prerequisite first is gone (Debian.Debian before Microsoft.WSL,
    the Microsoft.CmdPal* extensions and EdgeFavoritesForCmdPal before Microsoft.PowerToys). No
    install failure from this was shown: winget installs declared dependencies and the script carries
    on past a failed install. Suggested fix: none required, or state in the README that order is not
    significant.
F2. winget/packages.ps1:31-35: the Test-Path check duplicates what Get-Content already does under
    $ErrorActionPreference = 'Stop'; it only changes the exception type. Removing it means updating
    the missing-file test's exception type.
F3. tests/winget-packages.Tests.ps1: no test reads the shipped winget/packages.json any more; the
    removed comparison test was the only one that checked it parses and yields package IDs.
F4. tests/winget-packages.Tests.ps1:43-47: the test titled "stops before installing anything when
    packages.json is missing" asserts only the exception and message, not that winget was not called.

Pre-existing (reported separately; never blocking)
P1. tests/winget-packages.Tests.ps1: no test runs packages.ps1 with -DryRun.
P2. winget/packages.ps1:38: the moved 'DRY RUN' Write-Host line holds an em-dash.
P3. winget/packages.ps1:20: Install-Package's -Source parameter is never passed by any caller.
