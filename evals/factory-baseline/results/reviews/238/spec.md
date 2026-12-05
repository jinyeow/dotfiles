Spec lens (sonnet): all met, no blocking.
Sp1 LOW tests/winget-packages.Tests.ps1: -DryRun branch not exercised against the new loop. introduced.
Sp2 LOW winget/packages.ps1:31-35 explicit missing-file check redundant with ErrorActionPreference Stop (gives clearer message). introduced. keep or drop.
Sp3 LOW install order now alphabetical; no dependency found. no fix.
