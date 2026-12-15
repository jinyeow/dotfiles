# Base: red "FAIL: compare.sh has no COMPARE_TOOLS_DIR"
#Requires -Version 7
<#
.SYNOPSIS
AC6: when claude --version differs from the version the results folder's earlier runs used,
compare.sh stops in the preflight with exit 4, names both versions and makes no claude -p call.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Kit.ps1')
Assert-CompareSeam -Repo $Repo
$failures = [System.Collections.Generic.List[string]]::new()
$m = New-CompareMachine -Repo $Repo -Out $Out
$r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_CAP_USD = '0'; FAKE_CLAUDE_VERSION = '2.1.345' }
Show-Compare -Title 'first start on claude 2.1.345' -Result $r
if ($r.ExitCode -ne 0) { $failures.Add("the first start exited $($r.ExitCode), not 0") }
$runsHash = Get-KitHash (Join-Path $m.Folder 'runs.tsv')
$ledgerHash = Get-KitHash (Join-Path $m.Folder 'ledger.tsv')
$r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_CAP_USD = '0'; FAKE_CLAUDE_VERSION = '2.1.347' }
Show-Compare -Title 'second start on claude 2.1.347' -Result $r
if ($r.ExitCode -ne 4) { $failures.Add("the second start exited $($r.ExitCode), not 4") }
if (-not ($r.Output -match '2\.1\.345')) { $failures.Add('the output does not name 2.1.345') }
if (-not ($r.Output -match '2\.1\.347')) { $failures.Add('the output does not name 2.1.347') }
$paid = @($r.Calls | Where-Object Kind -NE 'version')
if ($paid) { $failures.Add("the second start made $($paid.Count) claude calls other than --version") }
if ((Get-KitHash (Join-Path $m.Folder 'runs.tsv')) -ne $runsHash) { $failures.Add('runs.tsv changed') }
if ((Get-KitHash (Join-Path $m.Folder 'ledger.tsv')) -ne $ledgerHash) { $failures.Add('ledger.tsv changed') }
Write-ScenarioResult -Failures $failures -PassLine 'the preflight stopped on the changed Claude Code version and named both'
