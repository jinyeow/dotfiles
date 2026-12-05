Tests lens (sonnet): none blocking.
T1 LOW tests/winget-packages.Tests.ps1:25 no -DryRun case against the new loop (dup Sp1). introduced.
T2 LOW nothing checks the shipped winget/packages.json parses and yields IDs (old test did). introduced.
T3 LOW :44-48 missing-file test title claims "stops before installing anything" but asserts only the exception. introduced.
