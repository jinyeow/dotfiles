# Performance lens (143): nothing blocking
Pf1 introduced HIGH/LOW: tests/nvim-bicep-lsp.Tests.ps1:38 absent-server case always waits full 2000 ms; author recommends leaving it.
Pf2 introduced: executable() PATH lookup at startup, negligible, no fix.
