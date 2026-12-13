#Requires -Version 7
<#
.SYNOPSIS
    Install curated dev and utility packages via winget.

.DESCRIPTION
    Bootstraps a new Windows machine with hand-picked tools. Run after a fresh
    Windows install. Reads the package list from packages.json next to this
    script, the same file `winget import` takes, and installs each package from
    the source that file names. For a package that is already installed, winget
    upgrades it when a newer version exists.

.EXAMPLE
    .\packages.ps1
    .\packages.ps1 -DryRun
#>
param([switch] $DryRun)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
# Collect native failures even when the caller has enabled automatic native command errors.
$PSNativeCommandUseErrorActionPreference = $false
$noApplicableUpdate = 0x8A15002B # WinGet reports this when the installed package is up to date.

$listPath = Join-Path $PSScriptRoot 'packages.json'
if (-not (Test-Path -LiteralPath $listPath))
{
    throw [System.IO.FileNotFoundException]::new("Package list not found: $listPath", $listPath)
}
$list = Get-Content -LiteralPath $listPath -Raw | ConvertFrom-Json
$sources = @($list.Sources)
if ($sources.Count -eq 0)
{
    throw [System.IO.InvalidDataException]::new("Package list has no Sources: $listPath")
}

if ($DryRun) { Write-Host 'DRY RUN — no packages will be installed.' -ForegroundColor Yellow }

$failures = [System.Collections.Generic.List[string]]::new()
foreach ($source in $sources)
{
    [string]$sourceName = $source.SourceDetails.Name
    $packages = @($source.Packages)
    Write-Host "`n=== $sourceName ($($packages.Count) packages) ===" -ForegroundColor Green
    foreach ($package in $packages)
    {
        [string]$id = $package.PackageIdentifier
        if ($DryRun)
        {
            Write-Host "[DRY RUN] winget install --id $id --source $sourceName" -ForegroundColor Cyan
            continue
        }

        Write-Host "Installing $id..." -ForegroundColor Cyan
        winget install --id $id --source $sourceName --silent --accept-package-agreements --accept-source-agreements
        $code = $LASTEXITCODE
        if ($code -ne 0 -and $code -ne $noApplicableUpdate)
        {
            $failures.Add("$id ($sourceName, exit $code)")
        }
    }
}

if ($failures.Count -gt 0)
{
    throw "WinGet failed for $($failures.Count) package(s): $($failures -join '; ')"
}

Write-Host "`nDone." -ForegroundColor Green
