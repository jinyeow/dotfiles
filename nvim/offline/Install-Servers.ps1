#Requires -Version 7
<#
.SYNOPSIS
    Step 4: install the language servers listed in nvim/language-servers.json whose download
    host is reachable.

.DESCRIPTION
    Each server names its installer and the host that installer downloads from. Servers
    installed through Volta or as .NET global tools are installed when the tool is on PATH
    and the host answers; otherwise the step says which tool or host is missing and moves
    on. Servers marked manual are only checked, with a line on how to get them. A server
    already present is left alone, so a re-run changes nothing. setup.ps1's langservers and
    biceptools modules read the same file. Returns one string per failed install.

.PARAMETER AssumeReachable
    Hosts to treat as reachable without probing them.
#>
[CmdletBinding()]
param(
    [string]$DataFile = (Join-Path $PSScriptRoot '../language-servers.json'),
    [string[]]$AssumeReachable = @()
)

$ErrorActionPreference = 'Stop'

$reachable = @{}
foreach ($name in $AssumeReachable) { $reachable[$name] = $true }

function Test-HostReachable
{
    param([Parameter(Mandatory)][string]$Name)
    if (-not $reachable.ContainsKey($Name))
    {
        try
        {
            Invoke-WebRequest -Uri "https://$Name/" -Method Head -TimeoutSec 10 -SkipHttpErrorCheck | Out-Null
            $reachable[$Name] = $true
        }
        catch
        {
            $reachable[$Name] = $false
        }
    }
    return $reachable[$Name]
}

$servers = (Get-Content $DataFile -Raw | ConvertFrom-Json).servers
$failures = [Collections.Generic.List[string]]::new()
$dotnetTools = $null

Write-Host '==> Language servers' -ForegroundColor Cyan
foreach ($server in $servers)
{
    $label = "    $($server.name)"
    if ($server.installer -eq 'manual')
    {
        if ($server.binary -and (Get-Command $server.binary -ErrorAction SilentlyContinue))
        {
            Write-Host "${label}: on PATH"
        }
        elseif ($server.binary)
        {
            Write-Host "${label}: not on PATH; from $($server.host), $($server.how)"
        }
        else
        {
            Write-Host "${label}: set up by hand; from $($server.host), $($server.how)"
        }
        continue
    }

    $tool = @{ volta = 'volta'; 'dotnet-tool' = 'dotnet' }[$server.installer]
    if (-not $tool)
    {
        $failures.Add("$($server.name): unknown installer '$($server.installer)' in $DataFile")
        continue
    }
    if ($server.installer -eq 'volta' -and (Get-Command $server.binary -ErrorAction SilentlyContinue))
    {
        Write-Host "${label}: current"
        continue
    }
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue))
    {
        Write-Host "${label}: skipped, $tool is not on PATH"
        continue
    }
    if ($server.installer -eq 'dotnet-tool')
    {
        if ($null -eq $dotnetTools) { $dotnetTools = (& dotnet tool list --global 2>$null | Out-String).ToLowerInvariant() }
        if ($dotnetTools -match "(?m)^$([regex]::Escape($server.package.ToLowerInvariant()))\s")
        {
            Write-Host "${label}: current"
            continue
        }
    }
    if (-not (Test-HostReachable -Name $server.host))
    {
        Write-Host "${label}: skipped, $($server.host) is not reachable"
        continue
    }

    if ($server.installer -eq 'volta')
    {
        & volta install $server.package | Out-Host
    }
    elseif ($server.prerelease)
    {
        & dotnet tool install --global $server.package --prerelease | Out-Host
    }
    else
    {
        & dotnet tool install --global $server.package | Out-Host
    }
    if ($LASTEXITCODE -eq 0)
    {
        Write-Host "${label}: installed $($server.package)"
    }
    else
    {
        $failures.Add("$($server.name): $tool install of $($server.package) failed (exit $LASTEXITCODE)")
    }
}
return $failures
