#Requires -Version 7
<#
.SYNOPSIS
    Step 1: place every plugin in nvim-pack-lock.json at its pinned revision, from codeload.

.DESCRIPTION
    vim.pack treats a directory under <data>/site/pack/core/opt that matches a lockfile
    entry as installed and loads it with :packadd, without git. A `.codeload-rev` file in
    each plugin directory records the revision, so a re-run skips plugins already current.
    Writes progress to the host and returns one string per failure.
#>
[CmdletBinding()]
param(
    [string]$OptDir,
    [string]$Lockfile = (Join-Path $PSScriptRoot '../nvim-pack-lock.json'),
    [string]$ArchiveRoot = 'https://codeload.github.com'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')

if (-not $OptDir) { $OptDir = Get-NvimOptDir }
if (-not (Test-Path $Lockfile))
{
    return "plugins: lockfile not found at '$Lockfile'."
}

Write-Host "==> Plugins into $OptDir" -ForegroundColor Cyan
$plugins = (Get-Content $Lockfile -Raw | ConvertFrom-Json).plugins
$failures = [Collections.Generic.List[string]]::new()
$installed = 0
$current = 0

foreach ($name in ($plugins.PSObject.Properties.Name | Sort-Object))
{
    $entry = $plugins.$name
    if (-not $entry.src -or -not $entry.rev)
    {
        $failures.Add("${name}: lockfile entry missing src/rev")
        continue
    }
    $dest = Join-Path $OptDir $name
    $marker = Join-Path $dest '.codeload-rev'
    if ((Test-Path $marker) -and ((Get-Content $marker -Raw).Trim() -eq $entry.rev))
    {
        Write-Verbose "skip plugin $name (current)"
        $current++
        continue
    }
    try
    {
        $or = Get-OwnerRepo -Src $entry.src
        Write-Host "    + $name ($($or.Owner)/$($or.Repo)@$(Get-ShortRev $entry.rev))"
        Install-CodeloadArchive -Owner $or.Owner -Repo $or.Repo -Rev $entry.rev -Dest $dest -ArchiveRoot $ArchiveRoot
        Set-Content -Path $marker -Value $entry.rev -NoNewline
        $installed++
    }
    catch
    {
        $failures.Add("${name}: $($_.Exception.Message)")
    }
}
Write-Host "    plugins: $installed installed, $current current, $($failures.Count) failed"
return $failures
