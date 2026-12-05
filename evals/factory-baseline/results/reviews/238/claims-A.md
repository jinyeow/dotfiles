Diff: `git -C /home/user/eval-runs/238-pipeline diff a6c7c73f1e02bb157d44c88ea7cf054c0f8e0f9d 980060f -- . ':!.agents'`. Head 980060f, merge-base a6c7c73f1e02bb157d44c88ea7cf054c0f8e0f9d.
Facts: /home/user/eval-runs/facts-238-pipeline.md. Spec: /home/user/eval-tools/issues/238.md.

### C1
- Claim: packages.ps1 now installs packages in the alphabetical order of packages.json. At the merge-base it installed Microsoft.PowerToys before the Microsoft.CmdPal* extensions, Microsoft.WSL before Debian.Debian, and Volta.Volta before OpenJS.NodeJS.22; now each of those pairs runs in the reverse order, and the later package of each pair depends on the earlier one being installed.
- Location: winget/packages.ps1:31-40; winget/packages.json
- Failure scenario: On a fresh machine, run packages.ps1; Debian.Debian and the CmdPal extensions are installed before WSL and PowerToys.

### C2
- Claim: When packages.json has an empty Packages array, packages.ps1 calls Install-Package with an empty ID.
- Location: winget/packages.ps1:36
- Failure scenario: Set `"Packages": []` in packages.json and run `packages.ps1 -DryRun`; it prints `[DRY RUN] winget install ` with no ID.

### C3
- Claim: The explicit Test-Path check that throws FileNotFoundException for a missing packages.json duplicates what Get-Content already does under $ErrorActionPreference = 'Stop'.
- Location: winget/packages.ps1:31-35
- Failure scenario: Remove the check; a missing packages.json still stops the script before any install, with a different exception type.
