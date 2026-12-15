# Base: red "FAIL: compare.sh has no COMPARE_TOOLS_DIR"
#Requires -Version 7
<#
.SYNOPSIS
AC7: when a stage ends on Claude Code's usage limit, compare.sh stops after that stage with exit 3
and writes a setup-error row for each arm of the pair, whose note names the stage; no row of the
pair is shipped, rail or missing.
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
$r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_TASKS = '238'; FAKE_CLAUDE_STAGE = 'limit' }
Show-Compare -Title 'compare.sh --reps 1 on #238 with a stage that hits the usage limit' -Result $r
'== runs.tsv'
Get-Content -LiteralPath (Join-Path $m.Folder 'runs.tsv')
if ($r.ExitCode -ne 3) { $failures.Add("compare.sh exited $($r.ExitCode), not 3") }
$stages = @($r.Calls | Where-Object Kind -EQ 'stage').Count
if ($stages -ne 1) { $failures.Add("compare.sh ran $stages stages, not 1") }
$rows = @(Import-Csv -LiteralPath (Join-Path $m.Folder 'runs.tsv') -Delimiter "`t" | Where-Object { $_.task -eq '238' -and $_.rep -eq '1' })
foreach ($arm in 'old', 'new')
{
    $row = @($rows | Where-Object arm -EQ $arm)
    if ($row.Count -ne 1) { $failures.Add("runs.tsv has $($row.Count) rows for #238 $arm rep 1, not 1"); continue }
    if ($row[0].outcome -ne 'setup-error') { $failures.Add("#238 $arm rep 1 is $($row[0].outcome), not setup-error") }
    if ($row[0].note -notmatch 'formalize') { $failures.Add("the #238 $arm rep 1 note '$($row[0].note)' does not name the formalize stage") }
}
Write-ScenarioResult -Failures $failures -PassLine 'the run stopped after the blocked stage with a setup-error row for each arm'
