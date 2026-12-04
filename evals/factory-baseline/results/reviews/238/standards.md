Standards lens (sonnet): no blocking.
St1 LOW winget/packages.ps1:39 'DRY RUN — no packages...' em-dash on a moved line. pre-existing.
St2 LOW :21 Install-Package $Source parameter never passed by the only caller. pre-existing; leave.
St3 LOW no check that the real packages.json parses with the expected shape (dup T2). introduced. Lens ran empty Packages [] -> StrictMode property error (contradicts B2).
