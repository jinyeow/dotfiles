Bugs lens (sonnet): 1 blocking (MED).
B1 MED blocking severity winget/packages.ps1:31-40: install order now alphabetical; old order put PowerToys before CmdPal extensions, WSL before Debian.Debian, Volta before NodeJS. Inferred dependency, not run. introduced.
B2 LOW :36 empty Packages array -> Install-Package '' (winget install --id ''). introduced.
