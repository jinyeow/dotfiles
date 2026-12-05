# AC2: winget/packages.ps1 holds no package ID from winget/packages.json.
$ids = @((Get-Content winget/packages.json -Raw | ConvertFrom-Json).Sources.Packages.PackageIdentifier)
$hard = @($ids | Where-Object { Select-String -LiteralPath winget/packages.ps1 -SimpleMatch -Pattern $_ -Quiet })
"ids-in-ps1=$($hard.Count)"
exit [int]($hard.Count -gt 0)
