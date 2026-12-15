# Base: red "FAIL: compare.sh has no COMPARE_TOOLS_DIR"
#Requires -Version 7
<#
.SYNOPSIS
AC2: when the sign-in probe gets an authentication error, compare.sh stops in the preflight with
exit 4 and names the sign-in check, before any judging or stage, and leaves runs.tsv and ledger.tsv
as they were.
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
$r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ FAKE_CLAUDE_SIGNIN = 'auth' }
Show-Compare -Title 'compare.sh --reps 1 with a sign-in that fails' -Result $r
if ($r.ExitCode -ne 4) { $failures.Add("compare.sh exited $($r.ExitCode), not 4") }
if (-not ($r.Output -match 'sign-in')) { $failures.Add('the output does not name the sign-in check') }
if (-not ($r.Calls | Where-Object Kind -EQ 'signin')) { $failures.Add('compare.sh made no sign-in call') }
$late = @($r.Calls | Where-Object Kind -In 'judge', 'stage')
if ($late) { $failures.Add("compare.sh made $($late.Count) judge or stage calls") }
if ((Get-KitHash (Join-Path $m.Folder 'runs.tsv')) -ne $runsHash) { $failures.Add('runs.tsv changed') }
if ((Get-KitHash (Join-Path $m.Folder 'ledger.tsv')) -ne $ledgerHash) { $failures.Add('ledger.tsv changed') }
Write-ScenarioResult -Failures $failures -PassLine 'the preflight stopped on the failed sign-in before any judging or stage'
