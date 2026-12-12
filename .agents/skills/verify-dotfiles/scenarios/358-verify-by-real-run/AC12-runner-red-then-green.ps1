# Base: red "FAIL: the runner printed no row for AC1-shout on the base"
#Requires -Version 7
<#
.SYNOPSIS
AC12: the scenario runner runs a spec's frozen scenario on the base, where it is red for the
reason it declares, and on the head, where it passes, with one evidence row per run.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Kit.ps1')
$path = Join-Path $Out 'fixture'
$fixture = New-ShoutFixture -Repo $Repo -Path $path -Scenarios @{
    'AC1-shout.ps1' = Get-ShoutScenario -BaseLine '# Base: red "FAIL: greet.ps1 has no -Shout"'
}
$failures = [System.Collections.Generic.List[string]]::new()
$runs = @(
    @{ Name = 'base'; Commit = $fixture.Base; Result = 'RED'; Key = 'FAIL: greet.ps1 has no -Shout'; ExitCode = 1 }
    @{ Name = 'head'; Commit = $fixture.Head; Result = 'PASS'; Key = 'PASS: greet.ps1 shouts'; ExitCode = 0 }
)
foreach ($run in $runs)
{
    $runner = Invoke-Runner -Fixture $path -Spec '1-shout' -Commit $run.Commit
    "== runner on the $($run.Name) $($run.Commit.Substring(0, 7)) (exit $($runner.ExitCode))"
    $runner.Output
    $row = $runner.Rows | Where-Object Criterion -EQ 'AC1-shout'
    if (-not $row)
    {
        $failures.Add("the runner printed no row for AC1-shout on the $($run.Name)")
        continue
    }
    if (-not $run.Commit.StartsWith($row.Commit)) { $failures.Add("the $($run.Name) row names commit $($row.Commit), not $($run.Commit.Substring(0, 7))") }
    if ($row.Result -ne $run.Result) { $failures.Add("the $($run.Name) row says $($row.Result), not $($run.Result)") }
    if (($row.Exit -eq 0) -ne ($run.Name -eq 'head')) { $failures.Add("the $($run.Name) row's exit code is $($row.Exit)") }
    if ($row.Key -notmatch [regex]::Escape($run.Key)) { $failures.Add("the $($run.Name) row's key output is '$($row.Key)', not '$($run.Key)'") }
    if ($runner.ExitCode -ne $run.ExitCode) { $failures.Add("the runner exited $($runner.ExitCode) on the $($run.Name), not $($run.ExitCode)") }
}
Write-ScenarioResult -Failures $failures -PassLine 'RED on the base for the declared reason, PASS on the head, one row each'
