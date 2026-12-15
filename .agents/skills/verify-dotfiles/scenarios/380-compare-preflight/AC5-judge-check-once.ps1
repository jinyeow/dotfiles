# Base: red "FAIL: compare.sh has no COMPARE_TOOLS_DIR"
#Requires -Version 7
<#
.SYNOPSIS
AC5: the sign-in check runs on every start; the judge check runs on the first start of a results
folder and on each --rejudge, and not on a later plain start.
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
$starts = @(
    @{ Title = 'first start'; Arguments = @('--reps', '1'); Judge = 1 }
    @{ Title = 'second start'; Arguments = @('--reps', '1'); Judge = 0 }
    @{ Title = '--rejudge'; Arguments = @('--rejudge'); Judge = 1 }
)
foreach ($start in $starts)
{
    $r = Invoke-Compare -Machine $m -Arguments $start.Arguments -Env @{ COMPARE_CAP_USD = '0' }
    Show-Compare -Title "compare.sh $($start.Arguments -join ' '), $($start.Title)" -Result $r
    if ($r.ExitCode -ne 0) { $failures.Add("the $($start.Title) exited $($r.ExitCode), not 0") }
    $signins = @($r.Calls | Where-Object Kind -EQ 'signin').Count
    $judges = @($r.Calls | Where-Object Kind -EQ 'judge').Count
    if ($signins -ne 1) { $failures.Add("the $($start.Title) made $signins sign-in calls, not 1") }
    if ($judges -ne $start.Judge) { $failures.Add("the $($start.Title) made $judges judge calls, not $($start.Judge)") }
}
Write-ScenarioResult -Failures $failures -PassLine 'sign-in ran on each start, the judge check on the first start and on --rejudge'
