#Requires -Version 7
<#
.SYNOPSIS
    Set up Neovim's plugins, Treesitter parsers, org grammar and language servers on a
    machine where github.com is blocked but codeload.github.com is reachable.

.DESCRIPTION
    Runs the steps under nvim/offline in order. Each step is also a script of its own:

    plugins  Install-NvimPlugins.ps1      plugins at their nvim-pack-lock.json revisions
    parsers  Install-NvimParsers.ps1      the parsers in lua/config/treesitter.lua
    org      Install-NvimOrgGrammar.ps1   orgmode's tree-sitter-org grammar
    servers  Install-NvimServers.ps1      the servers in language-servers.json, where reachable
    tools    Test-NvimTools.ps1           reports which command-line tools are on PATH

    Every nvim call runs without the user config, whose vim.pack.add would clone from
    github.com. Each step skips what is already current, so a second run changes nothing.

.PARAMETER Step
    The steps to run. Defaults to all of them.

.PARAMETER ArchiveRoot
    Where the plugin and grammar ZIPs come from: codeload, or a folder holding them as
    <owner>/<repo>/zip/<rev>.

.EXAMPLE
    ./Install-NvimPluginsOffline.ps1

.EXAMPLE
    ./Install-NvimPluginsOffline.ps1 -Step parsers -Verbose
#>
[CmdletBinding()]
param(
    [ValidateSet('plugins', 'parsers', 'org', 'servers', 'tools')]
    [string[]]$Step = @('plugins', 'parsers', 'org', 'servers', 'tools'),
    [string]$ArchiveRoot = 'https://codeload.github.com'
)

$ErrorActionPreference = 'Stop'
$offline = Join-Path $PSScriptRoot 'offline'
. (Join-Path $offline 'Common.ps1')

$optDir = $null
if ($Step | Where-Object { $_ -in 'plugins', 'parsers', 'org' }) { $optDir = Get-NvimOptDir }

$failures = [Collections.Generic.List[string]]::new()
foreach ($name in @('plugins', 'parsers', 'org', 'servers', 'tools'))
{
    if ($name -notin $Step) { continue }
    $result = switch ($name)
    {
        'plugins' { & (Join-Path $offline 'Install-NvimPlugins.ps1') -OptDir $optDir -ArchiveRoot $ArchiveRoot }
        'parsers' { & (Join-Path $offline 'Install-NvimParsers.ps1') -OptDir $optDir -ArchiveRoot $ArchiveRoot }
        'org' { & (Join-Path $offline 'Install-NvimOrgGrammar.ps1') -OptDir $optDir -ArchiveRoot $ArchiveRoot }
        'servers' { & (Join-Path $offline 'Install-NvimServers.ps1') }
        'tools' { & (Join-Path $offline 'Test-NvimTools.ps1') }
    }
    foreach ($line in @($result)) { if ($line) { $failures.Add([string]$line) } }
}

if ($failures.Count -gt 0)
{
    Write-Host ''
    Write-Warning "Finished with $($failures.Count) failure(s):"
    foreach ($line in $failures) { Write-Host "    - $line" -ForegroundColor Yellow }
    exit 1
}
Write-Host 'Done.' -ForegroundColor Green
