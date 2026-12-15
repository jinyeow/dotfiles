# Base: red "FAIL: compare.sh has no COMPARE_TOOLS_DIR"
#Requires -Version 7
<#
.SYNOPSIS
AC8: a start after a pair's setup-error rows removes them, so the pair is planned again and not
skipped as done.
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
$cells = "`t-`t-`t-`t-`t-`t-`t-`t-`t-`t-"
$m = New-CompareMachine -Repo $Repo -Out $Out -Runs @(
    "238`told`t1`tsetup-error`tstopped by the machine in the formalize stage: usage limit or sign-in$cells`tledger.tsv:238-old-1`ttranscripts/238-old-1/"
    "238`tnew`t1`tsetup-error`tstopped by the machine in the formalize stage: usage limit or sign-in$cells`tledger.tsv:238-new-1`ttranscripts/238-new-1/"
)
$r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_TASKS = '238'; COMPARE_CAP_USD = '0' }
Show-Compare -Title 'compare.sh --reps 1 on #238 after a setup-error' -Result $r
'== runs.tsv'
Get-Content -LiteralPath (Join-Path $m.Folder 'runs.tsv')
if ($r.ExitCode -ne 0) { $failures.Add("compare.sh exited $($r.ExitCode), not 0") }
$left = @(Import-Csv -LiteralPath (Join-Path $m.Folder 'runs.tsv') -Delimiter "`t" | Where-Object outcome -EQ 'setup-error')
if ($left) { $failures.Add("runs.tsv still holds $($left.Count) setup-error rows") }
Write-ScenarioResult -Failures $failures -PassLine 'the start removed the setup-error rows, so the pair runs again'
