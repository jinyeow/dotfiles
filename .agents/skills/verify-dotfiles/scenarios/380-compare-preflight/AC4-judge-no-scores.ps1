# Base: red "FAIL: compare.sh has no COMPARE_TOOLS_DIR"
#Requires -Version 7
<#
.SYNOPSIS
AC4: when the judge check's reply has no escaped, ac and false_pass scores, compare.sh stops in
the preflight with exit 4 and names the judge check, before any stage, and leaves runs.tsv and
ledger.tsv as they were.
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
$runsHash = Get-KitHash (Join-Path $m.Folder 'runs.tsv')
$ledgerHash = Get-KitHash (Join-Path $m.Folder 'ledger.tsv')
$r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ FAKE_CLAUDE_JUDGE = 'noscores' }
Show-Compare -Title 'compare.sh --reps 1 with a judge that gives no scores' -Result $r
if ($r.ExitCode -ne 4) { $failures.Add("compare.sh exited $($r.ExitCode), not 4") }
if (-not ($r.Output -match 'judge')) { $failures.Add('the output does not name the judge check') }
if (-not ($r.Calls | Where-Object Kind -EQ 'judge')) { $failures.Add('compare.sh made no judge call') }
$stages = @($r.Calls | Where-Object Kind -EQ 'stage')
if ($stages) { $failures.Add("compare.sh made $($stages.Count) stage calls") }
if ((Get-KitHash (Join-Path $m.Folder 'runs.tsv')) -ne $runsHash) { $failures.Add('runs.tsv changed') }
if ((Get-KitHash (Join-Path $m.Folder 'ledger.tsv')) -ne $ledgerHash) { $failures.Add('ledger.tsv changed') }
Write-ScenarioResult -Failures $failures -PassLine 'the preflight stopped on the judge reply with no scores before any stage'
