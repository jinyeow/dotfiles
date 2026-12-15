# Base: red "FAIL: the runner did not name AC1-shout.ps1"
#Requires -Version 7
<#
.SYNOPSIS
AC14: the scenario runner refuses to run a spec whose scenario changed after frozen.sha256 was
written: it exits 1, names the changed file and prints no evidence row.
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
Set-Content -LiteralPath (Join-Path $fixture.Folder 'AC1-shout.ps1') -Value "# Base: red `"FAIL`"`n'PASS: weakened'`nexit 0"
Invoke-KitGit -Path $path -Arguments @('commit', '-qam', 'test: weaken the scenario') | Out-Null
$head = "$(Invoke-KitGit -Path $path -Arguments @('rev-parse', 'HEAD'))"
$runner = Invoke-Runner -Fixture $path -Spec '1-shout' -Commit $head
"== runner on the head $($head.Substring(0, 7)) (exit $($runner.ExitCode))"
$runner.Output
$failures = [System.Collections.Generic.List[string]]::new()
if ($runner.ExitCode -ne 1) { $failures.Add("the runner exited $($runner.ExitCode), not 1") }
if (-not ($runner.Output | Where-Object { $_ -match 'AC1-shout\.ps1' })) { $failures.Add('the runner did not name AC1-shout.ps1') }
if ($runner.Rows.Count -gt 0) { $failures.Add("the runner printed $($runner.Rows.Count) evidence rows") }
Write-ScenarioResult -Failures $failures -PassLine 'the runner refused the changed scenario and named it'
