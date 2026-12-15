# Base: red "FAIL: the lint accepted a spec with no Public surface section"
#Requires -Version 7
<#
.SYNOPSIS
AC16: the spec lint requires a Public surface section and a Scenarios line, a scenario script as
each built criterion's Verification run (a `judged` criterion needs none), and no change plan slice that touches the scenario folder.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Kit.ps1')
New-Item -ItemType Directory -Path $Out -Force | Out-Null
$folder = '.agents/skills/verify-dotfiles/scenarios/1-shout/'
$valid = @"
## Problem

greet.ps1 cannot shout.

## Objective

``pwsh greet.ps1 -Name Ada -Shout`` prints ``HELLO, ADA``.

## Public surface

- ``greet.ps1 -Name <name> -Shout``: prints the greeting in upper case.

## Non-goals

- Other languages.

## Door type

``two-way``: one script, reverted by one commit.

## Risk tier

``T0``: a one-line change.

## Baseline

- ``pwsh .agents/skills/verify-dotfiles/verify.ps1 scenarios -Spec 1-shout -Commit main`` → AC1-shout RED: ``FAIL: greet.ps1 has no -Shout``

## Acceptance criteria

| ID | Scenario | Verification run | Regression test | Pass condition |
|---|---|---|---|---|
| AC1 | Given greet.ps1, when it runs with -Name Ada -Shout | ``$($folder)AC1-shout.ps1`` | ``Invoke-Pester tests`` | Prints ``HELLO, ADA``. |
| AC2 | Given the change, when a person reads the README (attended) | The README | none | It documents -Shout. |
| AC3 | Given the change, when a person reads the help text (judged) | ``Invoke-Pester tests`` and the help text of greet.ps1 | none | The help text explains -Shout. |

Scenarios: ``$folder`` sha256 ``$('a' * 64)``

## Health floor

- ``Invoke-Pester tests`` → 0 failed.

## Decisions

- -Shout is a switch.

## Change plan

1. [behaviour] Add -Shout (AC1, AC2, AC3)
   Files: greet.ps1, README.md
"@
$cases = @(
    @{ Name = 'valid'; Text = $valid; Exit = 0; Line = 'Lint: pass\.'; Failure = 'the lint rejected a spec that meets every rule, with a judged criterion that has no scenario script' }
    @{ Name = 'no-surface'; Text = ($valid -replace '(?s)## Public surface.*?(?=## Non-goals)', ''); Exit = 1; Line = 'Public surface'; Failure = 'the lint accepted a spec with no Public surface section' }
    @{ Name = 'no-scenarios-line'; Text = ($valid -replace '(?m)^Scenarios: .*\r?\n', ''); Exit = 1; Line = 'Scenarios'; Failure = 'the lint accepted a spec with no Scenarios line' }
    @{ Name = 'files-touch'; Text = ($valid -replace 'Files: greet\.ps1, README\.md', "Files: greet.ps1, README.md, $($folder)AC1-shout.ps1"); Exit = 1; Line = [regex]::Escape($folder.TrimEnd('/')); Failure = 'the lint accepted a slice whose Files line names the scenario folder' }
    @{ Name = 'not-a-scenario'; Text = ($valid -replace [regex]::Escape("``$($folder)AC1-shout.ps1``"), '`pwsh greet.ps1 -Name Ada -Shout`'); Exit = 1; Line = '\bAC1\b'; Failure = 'the lint accepted a built criterion whose Verification run is no scenario script' }
)
$lint = Join-Path $Repo 'ai-agents/skills/formalize-spec/scripts/Test-SpecContract.ps1'
$failures = [System.Collections.Generic.List[string]]::new()
foreach ($case in $cases)
{
    $spec = Join-Path $Out "$($case.Name).md"
    Set-Content -LiteralPath $spec -Value $case.Text
    $output = @(& pwsh -NoProfile -File $lint -Path $spec -RequireChangePlan 2>&1 | ForEach-Object { "$_" })
    $exitCode = $LASTEXITCODE
    "== $($case.Name) (exit $exitCode)"
    $output
    if ($exitCode -ne $case.Exit -or -not ($output | Where-Object { $_ -match $case.Line })) { $failures.Add($case.Failure) }
}
Write-ScenarioResult -Failures $failures -PassLine 'the lint passes the valid spec and names each broken rule'
