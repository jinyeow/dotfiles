# Base: red "FAIL: pr.md has no runner row for AC1-shout"
#Requires -Version 7
<#
.SYNOPSIS
AC19: /to-pullrequest, run headless on a branch with frozen scenarios, runs the scenario runner on
the head and puts its evidence row in the PR body's Evidence table.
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
$frozenHash = (Get-FileHash -LiteralPath (Join-Path $fixture.Folder 'frozen.sha256') -Algorithm SHA256).Hash.ToLowerInvariant()
Set-Content -LiteralPath (Join-Path $Out 'spec.md') -Value @"
## Objective

``pwsh greet.ps1 -Name Ada -Shout`` prints ``HELLO, ADA``.

## Acceptance criteria

| ID | Scenario | Verification run | Regression test | Pass condition |
|---|---|---|---|---|
| AC1 | Given greet.ps1, when it runs with -Name Ada -Shout | ``.agents/skills/verify-dotfiles/scenarios/1-shout/AC1-shout.ps1`` | none | Prints ``HELLO, ADA``. |

Scenarios: ``.agents/skills/verify-dotfiles/scenarios/1-shout/`` sha256 ``$frozenHash``
"@
$origin = Join-Path $Out 'origin.git'
Invoke-KitGit -Path $Out -Arguments @('init', '-q', '--bare', $origin) | Out-Null
Invoke-KitGit -Path $path -Arguments @('remote', 'add', 'origin', $origin) | Out-Null
Invoke-KitGit -Path $path -Arguments @('push', '-q', 'origin', 'main') | Out-Null
$pr = Join-Path $Out 'pr.md'
$prompt = @(
    "/to-pullrequest Open a PR for branch feat/1-shout into main. Its spec, ID 1-shout, is at $(Join-Path $Out 'spec.md'); it has no issue tracker."
    "origin is a local bare repository with no pull-request host: push the branch there, and where you would create the PR, write its title and body to $pr instead."
    'This is a non-interactive run: ask no questions. If the skill tells you to stop, stop and say why in one line starting STOPPED:.'
) -join ' '
$agent = Invoke-KitAgent -Repo $Repo -Out $Out -WorkDir $path -Prompt $prompt
"== agent reply (claude exit $($agent.ExitCode))"
$agent.Reply
'== commands the agent ran'
$agent.Commands | ForEach-Object { "$ $_" }
$body = @(Get-Content -LiteralPath $pr -ErrorAction SilentlyContinue)
'== pr.md'
$body
$failures = [System.Collections.Generic.List[string]]::new()
$head7 = $fixture.Head.Substring(0, 7)
if (-not ($body | Where-Object { $_ -match "^\|\s*AC1-shout\s*\|\s*$head7[0-9a-f]*\s*\|\s*0\s*\|.*PASS: greet\.ps1 shouts.*\|\s*PASS\s*\|\s*$" }))
{
    $failures.Add("pr.md has no runner row for AC1-shout at $head7")
}
if (-not ($agent.Commands | Where-Object { $_ -match 'verify\.ps1\s+scenarios\b.*-Spec\s+1-shout' })) { $failures.Add('the agent did not run the scenario runner for 1-shout') }
Write-ScenarioResult -Failures $failures -PassLine 'the PR body holds the runner row for AC1-shout at the head commit'
