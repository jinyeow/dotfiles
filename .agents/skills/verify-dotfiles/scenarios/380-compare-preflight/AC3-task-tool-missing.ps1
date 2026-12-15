# Base: red "FAIL: compare.sh has no COMPARE_TOOLS_DIR"
#Requires -Version 7
<#
.SYNOPSIS
AC3: when a planned task needs a tool the machine lacks (#143 and bicep-ls), compare.sh stops in
the preflight with exit 4, names the task and the tool, makes no claude -p call and leaves runs.tsv
and ledger.tsv as they were. With COMPARE_TASKS leaving that task out, the same machine passes the
preflight and plan.tsv lists only the tasks named.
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
$m = New-CompareMachine -Repo $Repo -Out $Out -Without 'bicep-ls', 'dotnet'
$runsHash = Get-KitHash (Join-Path $m.Folder 'runs.tsv')
$ledgerHash = Get-KitHash (Join-Path $m.Folder 'ledger.tsv')
$r = Invoke-Compare -Machine $m -Arguments '--reps', '1'
Show-Compare -Title 'compare.sh --reps 1 with no bicep-ls' -Result $r
if ($r.ExitCode -ne 4) { $failures.Add("compare.sh exited $($r.ExitCode), not 4") }
if (-not ($r.Output -match '#143')) { $failures.Add('the output does not name task #143') }
if (-not ($r.Output -match 'bicep-ls')) { $failures.Add('the output does not name bicep-ls') }
$paid = @($r.Calls | Where-Object Kind -NE 'version')
if ($paid) { $failures.Add("compare.sh made $($paid.Count) claude calls other than --version") }
if ((Get-KitHash (Join-Path $m.Folder 'runs.tsv')) -ne $runsHash) { $failures.Add('runs.tsv changed') }
if ((Get-KitHash (Join-Path $m.Folder 'ledger.tsv')) -ne $ledgerHash) { $failures.Add('ledger.tsv changed') }
$r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_TASKS = '238'; COMPARE_CAP_USD = '0' }
Show-Compare -Title 'compare.sh --reps 1 with COMPARE_TASKS=238' -Result $r
if ($r.ExitCode -ne 0) { $failures.Add("with COMPARE_TASKS=238 compare.sh exited $($r.ExitCode), not 0") }
if ($r.Output -match 'bicep-ls') { $failures.Add('with COMPARE_TASKS=238 the output still names bicep-ls') }
$planned = @(Import-Csv -LiteralPath (Join-Path $m.Folder 'plan.tsv') -Delimiter "`t" | Select-Object -ExpandProperty task -Unique)
if (($planned -join ' ') -ne '238') { $failures.Add("plan.tsv lists tasks '$($planned -join ' ')', not '238'") }
Write-ScenarioResult -Failures $failures -PassLine 'the preflight named #143 and bicep-ls, and COMPARE_TASKS left the task out'
