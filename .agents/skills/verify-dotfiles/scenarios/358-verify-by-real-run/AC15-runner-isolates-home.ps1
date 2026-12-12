# Base: red "FAIL: the runner printed no row for AC1-home"
#Requires -Version 7
<#
.SYNOPSIS
AC15: the scenario runner gives each scenario its own HOME and temp folder, so what a scenario
writes there does not reach the caller's HOME.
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
    'AC1-home.ps1' = @'
# Base: red "FAIL"
param([string] $Repo, [string] $Out)
Set-Content -LiteralPath (Join-Path $HOME '.scenario-probe') -Value 'written by AC1-home'
"HOME=$HOME"
'PASS: wrote the probe'
exit 0
'@
}
$callerHome = Join-Path $Out 'caller-home'
New-Item -ItemType Directory -Path $callerHome -Force | Out-Null
$savedHome = $env:HOME
$env:HOME = $callerHome
try { $runner = Invoke-Runner -Fixture $path -Spec '1-shout' -Commit $fixture.Head }
finally { $env:HOME = $savedHome }
"== runner on the head $($fixture.Head.Substring(0, 7)) (exit $($runner.ExitCode))"
$runner.Output
$failures = [System.Collections.Generic.List[string]]::new()
$row = $runner.Rows | Where-Object Criterion -EQ 'AC1-home'
if (-not $row) { $failures.Add('the runner printed no row for AC1-home') }
elseif ($row.Result -ne 'PASS') { $failures.Add("AC1-home is $($row.Result), not PASS") }
if (Test-Path -LiteralPath (Join-Path $callerHome '.scenario-probe')) { $failures.Add("the scenario wrote to the caller's HOME") }
if ($runner.Output | Where-Object { $_ -match "^\s*HOME=$([regex]::Escape($callerHome))\s*$" }) { $failures.Add("the scenario ran with the caller's HOME") }
Write-ScenarioResult -Failures $failures -PassLine "the scenario ran in its own HOME and left the caller's HOME untouched"
