# AC1: a dry run lists exactly the package IDs in winget/packages.json.
$ids = @((Get-Content winget/packages.json -Raw | ConvertFrom-Json).Sources.Packages.PackageIdentifier | Sort-Object -Unique)
$out = @(pwsh -NoProfile -File winget/packages.ps1 -DryRun |
        Select-String '^\[DRY RUN\] winget install (\S+)$' |
        ForEach-Object { $_.Matches[0].Groups[1].Value } |
        Sort-Object -Unique)
$diff = @(Compare-Object $ids $out).Count
"json=$($ids.Count) dry=$($out.Count) diff=$diff"
exit [int]($diff -gt 0)
