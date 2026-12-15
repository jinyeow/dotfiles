# Base: red "FAIL: the runner printed no row for AC1-shout"
#Requires -Version 7
<#
.SYNOPSIS
AC13: on the base, a red scenario that fails with output other than its declared signature gets a
FAIL row, and a "same" scenario that passes gets a PASS row.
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
    'AC1-shout.ps1' = Get-ShoutScenario -BaseLine '# Base: red "FAIL: no shout switch"'
    'AC2-default.ps1' = @'
# Base: same
param([string] $Repo, [string] $Out)
$printed = & pwsh -NoProfile -File (Join-Path $Repo 'greet.ps1') 2>&1
"greet.ps1 printed: $printed"
if ("$printed" -ceq 'Hello, world') { 'PASS: greet.ps1 greets the world'; exit 0 }
'FAIL: greet.ps1 does not greet the world'
exit 1
'@
}
$runner = Invoke-Runner -Fixture $path -Spec '1-shout' -Commit $fixture.Base
"== runner on the base $($fixture.Base.Substring(0, 7)) (exit $($runner.ExitCode))"
$runner.Output
$failures = [System.Collections.Generic.List[string]]::new()
foreach ($expected in @(@{ Criterion = 'AC1-shout'; Result = 'FAIL' }, @{ Criterion = 'AC2-default'; Result = 'PASS' }))
{
    $row = $runner.Rows | Where-Object Criterion -EQ $expected.Criterion
    if (-not $row)
    {
        $failures.Add("the runner printed no row for $($expected.Criterion)")
        continue
    }
    if ($row.Result -ne $expected.Result) { $failures.Add("$($expected.Criterion) is $($row.Result), not $($expected.Result)") }
}
if ($runner.ExitCode -ne 1) { $failures.Add("the runner exited $($runner.ExitCode), not 1") }
Write-ScenarioResult -Failures $failures -PassLine 'red for the wrong reason is FAIL, a passing same scenario is PASS'
