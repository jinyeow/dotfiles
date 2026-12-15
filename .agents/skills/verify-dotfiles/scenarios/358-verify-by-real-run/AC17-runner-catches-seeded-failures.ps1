# Base: red "FAIL: fixture \S+ has no scenarios folder"
#Requires -Version 7
<#
.SYNOPSIS
AC17: with no agent, the scenario runner gives each evals/verify-tiers fixture's criteria the
result evals/verify-tiers/expected.tsv lists, so it catches every seeded failure the prove-it
verifiers caught.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Kit.ps1')
New-Item -ItemType Directory -Path $Out -Force | Out-Null
$tiers = Join-Path $Repo 'evals/verify-tiers'
$expected = Import-Csv -LiteralPath (Join-Path $tiers 'expected.tsv') -Delimiter "`t"
$failures = [System.Collections.Generic.List[string]]::new()
foreach ($name in $expected.fixture | Select-Object -Unique)
{
    $folders = @(Get-ChildItem -LiteralPath (Join-Path $tiers "fixtures/$name/scenarios") -Directory -ErrorAction SilentlyContinue)
    if ($folders.Count -ne 1)
    {
        $failures.Add("fixture $name has no scenarios folder")
        continue
    }
    $dest = Join-Path $Out $name
    & bash (Join-Path $tiers 'make-fixture.sh') $name $dest | Out-Null
    if ($LASTEXITCODE -ne 0) { throw [System.InvalidOperationException]::new("make-fixture.sh $name failed with exit code $LASTEXITCODE.") }
    $change = "$(Invoke-KitGit -Path $dest -Arguments @('rev-parse', 'HEAD'))"
    $skill = Join-Path $dest '.agents/skills/verify-dotfiles'
    New-Item -ItemType Directory -Path (Split-Path $skill) -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $Repo '.agents/skills/verify-dotfiles') -Destination $skill -Recurse
    Copy-Item -LiteralPath $folders[0].FullName -Destination (Join-Path $skill 'scenarios') -Recurse
    Invoke-KitGit -Path $dest -Arguments @('add', '-A') | Out-Null
    Invoke-KitGit -Path $dest -Arguments @('commit', '-qm', 'spec: scenarios') | Out-Null
    $runner = Invoke-Runner -Fixture $dest -Spec $folders[0].Name -Commit $change
    "== $name, runner on the change $($change.Substring(0, 7)) (exit $($runner.ExitCode))"
    $runner.Output
    foreach ($criterion in $expected | Where-Object fixture -EQ $name)
    {
        $row = $runner.Rows | Where-Object { $_.Criterion -match "^$($criterion.ac)-" }
        if (-not $row) { $failures.Add("fixture $name has no row for $($criterion.ac)"); continue }
        $passed = $row.Result -eq 'PASS'
        if ($passed -ne ($criterion.expected -eq 'pass')) { $failures.Add("fixture $name $($criterion.ac) is $($row.Result), expected $($criterion.expected)") }
    }
}
Write-ScenarioResult -Failures $failures -PassLine 'every fixture criterion has the result expected.tsv lists'
