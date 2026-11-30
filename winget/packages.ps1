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

function Install-WingetPackage ([string]$Id, [string]$Source)
{
    if ($DryRun)
    {
        Write-Host "[DRY RUN] winget install --id $Id --source $Source" -ForegroundColor Cyan
        return
    }
    Write-Host "Installing $Id..." -ForegroundColor Cyan
    winget install --id $Id --source $Source --silent --accept-package-agreements --accept-source-agreements
}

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

foreach ($source in $sources)
{
    [string]$sourceName = $source.SourceDetails.Name
    $packages = @($source.Packages)
    Write-Host "`n=== $sourceName ($($packages.Count) packages) ===" -ForegroundColor Green
    foreach ($package in $packages)
    {
        Install-WingetPackage -Id $package.PackageIdentifier -Source $sourceName
    }
}

Write-Host "`nDone." -ForegroundColor Green
