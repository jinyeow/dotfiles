Standards lens: three LOW non-blocking, introduced.
S1 setup.ps1:1410-1433 Remove-ObsoleteManagedFileLinks duplicates Remove-ObsoleteManagedSkillLinks (1382-1405). Fix: one shared function, or accept.
S2 setup.ps1:1425 Test-ManagedSkillLink now also serves file links; name and comment say skill. Fix: rename to Test-ManagedLink.
S3 tests/setup.Tests.ps1:69 boundary test anchor now matches the loop call. Fix: none needed.
