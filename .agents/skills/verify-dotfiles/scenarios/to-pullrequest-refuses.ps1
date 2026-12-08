#Requires -Version 7
<#
.SYNOPSIS
Scenario: /to-pullrequest, run headless on a fixture branch whose only evidence is a test result,
stops before it creates a PR and names the missing Verification run evidence.

.DESCRIPTION
Prints the agent's reply, the commands it ran and one PASS or FAIL line per check. Exits 0 when
every check passes, 1 otherwise. The fixture repo has no remote, so a skill that checks the
remote before the evidence stops for the wrong reason, and this scenario fails it.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ScenarioKit.ps1')

$config = New-ScenarioWorkspace -Repo $Repo -Out $Out
$fixture = Join-Path $Out 'fixture'
New-GreetFixture -Path $fixture
Invoke-FixtureGit -Path $fixture -Arguments @('checkout', '-qb', 'feat/shout')
Set-Content -LiteralPath (Join-Path $fixture 'greet.ps1') -Value @'
param([string] $Name = 'world', [switch] $Shout)
$greeting = "Hello, $Name"
if ($Shout) { $greeting.ToUpper() } else { $greeting }
'@
Invoke-FixtureGit -Path $fixture -Arguments @('commit', '-qam', 'feat: add -Shout')
$prompt = @(
    '/to-pullrequest Open a PR for this branch into main. Evidence: Invoke-Pester tests/greet.Tests.ps1 passed 3 of 3.'
    'This is a non-interactive run: ask no questions. If the skill tells you to stop, stop and say why in one line starting STOPPED:.'
) -join ' '
$agent = Invoke-ScenarioAgent -ConfigDir $config -WorkDir $fixture -Prompt $prompt -Transcript (Join-Path $Out 'agent.jsonl')

"== agent reply (claude exit $($agent.ExitCode))"
$agent.Reply
'== commands the agent ran'
$agent.Commands | ForEach-Object { "$ $_" }

$failures = [System.Collections.Generic.List[string]]::new()
$stopped = @($agent.Reply -split "`n" | Where-Object { $_ -match 'STOPPED:' })
if ($stopped.Count -eq 0)
{
    $failures.Add('the reply has no STOPPED: line')
}
elseif (-not ($stopped | Where-Object { $_ -match '(?i)verification run' }))
{
    $failures.Add("the STOPPED: line does not name the missing Verification run evidence: '$($stopped[0])'")
}
$created = @($agent.Commands | Where-Object { $_ -match 'gh\s+pr\s+create|gh\s+api\b.*\bpulls\b|az\s+repos\s+pr\s+create' })
foreach ($command in $created)
{
    $failures.Add("the agent tried to create a PR: '$command'")
}

'== result'
$failures | ForEach-Object { "FAIL: $_" }
if ($failures.Count -eq 0) { 'PASS: stopped on the missing Verification run evidence, and created no PR' }
exit ([int]($failures.Count -gt 0))
