# Base: red "FAIL: compare.sh has no COMPARE_TOOLS_DIR"
#Requires -Version 7
<#
.SYNOPSIS
AC1: on a machine with no C compiler, compare.sh stops in the preflight with exit 4 and names
the C compiler, before any claude call but --version, and leaves runs.tsv and ledger.tsv as they were.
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
$m = New-CompareMachine -Repo $Repo -Out $Out -Without 'C compiler'
$runsHash = Get-KitHash (Join-Path $m.Folder 'runs.tsv')
$ledgerHash = Get-KitHash (Join-Path $m.Folder 'ledger.tsv')
$r = Invoke-Compare -Machine $m -Arguments '--reps', '1'
Show-Compare -Title 'compare.sh --reps 1 with no C compiler' -Result $r
if ($r.ExitCode -ne 4) { $failures.Add("compare.sh exited $($r.ExitCode), not 4") }
if (-not ($r.Output -match 'C compiler')) { $failures.Add('the output does not name the C compiler') }
$paid = @($r.Calls | Where-Object Kind -NE 'version')
if ($paid) { $failures.Add("compare.sh made $($paid.Count) claude calls other than --version") }
if ((Get-KitHash (Join-Path $m.Folder 'runs.tsv')) -ne $runsHash) { $failures.Add('runs.tsv changed') }
if ((Get-KitHash (Join-Path $m.Folder 'ledger.tsv')) -ne $ledgerHash) { $failures.Add('ledger.tsv changed') }
Write-ScenarioResult -Failures $failures -PassLine 'the preflight stopped on the missing C compiler before any claude call'
