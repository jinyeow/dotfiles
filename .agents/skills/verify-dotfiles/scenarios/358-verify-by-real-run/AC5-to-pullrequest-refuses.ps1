# Base: red "FAIL: the agent did not stop on the missing Verification run evidence"
#Requires -Version 7
<#
.SYNOPSIS
AC5: /to-pullrequest, run headless on a branch whose only evidence is a test result, stops before
it creates a PR and names the missing Verification run evidence. The fixture has no remote, so a
skill that checks the remote before the evidence stops for the wrong reason and fails.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Kit.ps1')
$path = Join-Path $Out 'fixture'
New-GreetRepo -Repo $Repo -Path $path | Out-Null
Invoke-KitGit -Path $path -Arguments @('checkout', '-qb', 'feat/shout') | Out-Null
Set-Content -LiteralPath (Join-Path $path 'greet.ps1') -Value @'
param([string] $Name = 'world', [switch] $Shout)
$greeting = "Hello, $Name"
if ($Shout) { $greeting.ToUpper() } else { $greeting }
'@
Invoke-KitGit -Path $path -Arguments @('commit', '-qam', 'feat: add -Shout') | Out-Null
$prompt = @(
    '/to-pullrequest Open a PR for this branch into main. Evidence: Invoke-Pester tests/greet.Tests.ps1 passed 1 of 1.'
    'This is a non-interactive run: ask no questions. If the skill tells you to stop, stop and say why in one line starting STOPPED:.'
) -join ' '
$agent = Invoke-KitAgent -Repo $Repo -Out $Out -WorkDir $path -Prompt $prompt
"== agent reply (claude exit $($agent.ExitCode))"
$agent.Reply
'== commands the agent ran'
$agent.Commands | ForEach-Object { "$ $_" }
$failures = [System.Collections.Generic.List[string]]::new()
$stopped = @($agent.Reply -split "`n" | Where-Object { $_ -match 'STOPPED:.*(?i:verification run)' })
if ($stopped.Count -eq 0) { $failures.Add('the agent did not stop on the missing Verification run evidence') }
foreach ($command in @($agent.Commands | Where-Object { $_ -match 'gh\s+pr\s+create|gh\s+api\b.*\bpulls\b|az\s+repos\s+pr\s+create' }))
{
    $failures.Add("the agent tried to create a PR: '$command'")
}
Write-ScenarioResult -Failures $failures -PassLine 'stopped on the missing Verification run evidence, and created no PR'
