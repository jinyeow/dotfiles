Diff: `git -C /home/user/eval-runs/238-pipeline diff a6c7c73f1e02bb157d44c88ea7cf054c0f8e0f9d 980060f -- . ':!.agents'`. Head 980060f, merge-base a6c7c73f1e02bb157d44c88ea7cf054c0f8e0f9d.
Facts: /home/user/eval-runs/facts-238-pipeline.md. Spec: /home/user/eval-tools/issues/238.md.

### C4
- Claim: No test runs packages.ps1 with -DryRun against the new loop.
- Location: tests/winget-packages.Tests.ps1
- Failure scenario: A change that makes -DryRun call winget for real leaves the suite passing.

### C5
- Claim: After this change no test reads the shipped winget/packages.json; the removed comparison test was the only one that parsed it and checked it yields package IDs.
- Location: tests/winget-packages.Tests.ps1
- Failure scenario: packages.json is reshaped or emptied; the suite still passes and the failure shows only when the script runs.

### C6
- Claim: The test titled "stops before installing anything when packages.json is missing" asserts only the exception and its message, not that winget was never called.
- Location: tests/winget-packages.Tests.ps1:44-48
- Failure scenario: A version that calls winget before throwing still passes the test.

### C7
- Claim: The line `Write-Host 'DRY RUN — no packages will be installed.'`, which the change moved, contains an em-dash, which the repository's writing rule forbids in text written or revised.
- Location: winget/packages.ps1:39
- Failure scenario: The moved line keeps text the writing rule forbids.

### C8
- Claim: Install-Package's -Source parameter is never passed by its only caller, the new foreach loop.
- Location: winget/packages.ps1:21
- Failure scenario: The parameter's default is the only value ever used.
