#Requires -Version 7
<#
.SYNOPSIS
    Step 3: build orgmode's tree-sitter-org grammar from a codeload source.

.DESCRIPTION
    orgmode does not use nvim-treesitter: on first setup() it clones tree-sitter-org from
    github.com and builds it into its own plugin directory, so the parsers step does not
    cover it. This step stages the version pinned in orgmode's install.lua from codeload and
    lets orgmode build it from that folder, keeping orgmode's compiler arguments, install
    path and lock file. Run it after the plugins step: re-extracting orgmode removes
    parser/org.so and .org-ts-lock.json, so a plugin update also brings this step back.
    Needs a C compiler on PATH. Writes progress to the host and returns one string per
    failure.
#>
[CmdletBinding()]
param(
    [string]$OptDir,
    [string]$ArchiveRoot = 'https://codeload.github.com'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')

function Get-OrgLockVersion
{
    # A missing or unreadable lock means the grammar needs building.
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) { return $null }
    try
    {
        return (Get-Content $Path -Raw | ConvertFrom-Json).version
    }
    catch
    {
        return $null
    }
}

if (-not $OptDir) { $OptDir = Get-NvimOptDir }
$orgDir = Join-Path $OptDir 'orgmode'
$orgInstallLua = Join-Path $orgDir 'lua/orgmode/utils/treesitter/install.lua'

if (-not (Test-Path $orgDir))
{
    Write-Verbose 'orgmode is not installed; nothing to build.'
    return
}
if (-not (Test-Path $orgInstallLua))
{
    return "org grammar: '$orgInstallLua' is missing, so the pinned grammar version is unknown."
}
$versionMatch = [regex]::Match((Get-Content $orgInstallLua -Raw), "required_version\s*=\s*'([^']+)'")
if (-not $versionMatch.Success)
{
    return "org grammar: no 'required_version' in $orgInstallLua, so the pinned grammar version is unknown."
}
$orgVersion = $versionMatch.Groups[1].Value
$orgParser = Join-Path $orgDir 'parser/org.so'
$orgLock = Join-Path $orgDir '.org-ts-lock.json'

if ((Test-Path $orgParser) -and (Get-OrgLockVersion -Path $orgLock) -eq $orgVersion)
{
    Write-Host "==> Org grammar: current ($orgVersion)" -ForegroundColor Cyan
    return
}
$compiler = Find-CCompiler
if (-not $compiler)
{
    return "org grammar: no C compiler on PATH (winget install zig.zig)."
}

Write-Host "==> Org grammar: building $orgVersion (compiler: $($compiler.Name))" -ForegroundColor Cyan
$staging = Join-Path ([IO.Path]::GetTempPath()) ('nvimorg_' + [guid]::NewGuid().ToString('N'))
try
{
    $orgSrc = Join-Path $staging 'tree-sitter-org'
    Install-CodeloadArchive -Owner 'nvim-orgmode' -Repo 'tree-sitter-org' -Rev $orgVersion -Dest $orgSrc -ArchiveRoot $ArchiveRoot

    # orgmode moves the built parser into parser/ but never creates that directory.
    New-Item -ItemType Directory -Force -Path (Split-Path $orgParser -Parent) | Out-Null

    # run() hardcodes the github.com URL, so get_path is replaced to return the staged copy.
    $env:NVIMOFF_ORGSRC = $orgSrc
    $init = Join-Path $staging 'orginstall.lua'
    Set-Content -Path $init -Encoding utf8 -Value @'
vim.cmd('packadd orgmode')
local install = require('orgmode.utils.treesitter.install')
local Promise = require('orgmode.utils.promise')
install.get_path = function()
  return Promise.resolve(vim.env.NVIMOFF_ORGSRC)
end
local ok, err = pcall(function()
  return install.run('install')
end)
if not ok then
  io.stderr:write('org grammar install failed: ' .. tostring(err) .. '\n')
  vim.cmd('cquit 1')
end
'@
    $output = nvim --headless -u $init -c 'qa!' 2>&1 | Out-String
    $exit = $LASTEXITCODE
    Write-Verbose $output

    # Trust orgmode's lock file over the exit code.
    if ($exit -ne 0 -or -not (Test-Path $orgParser) -or (Get-OrgLockVersion -Path $orgLock) -ne $orgVersion)
    {
        return "org grammar: build failed (nvim exit $exit). Output: $output"
    }
    Write-Host "    org grammar: built $orgVersion"
}
catch
{
    return "org grammar: $($_.Exception.Message)"
}
finally
{
    Remove-Item $staging -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item Env:NVIMOFF_ORGSRC -ErrorAction SilentlyContinue
}
