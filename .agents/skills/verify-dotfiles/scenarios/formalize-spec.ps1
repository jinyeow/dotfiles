#Requires -Version 7
<#
.SYNOPSIS
Scenario: /formalize-spec, run headless on a fixture repo, writes a five-column criteria table
whose Verification runs call the fixture's script, and the spec lint passes it.

.DESCRIPTION
Prints the agent's reply, the commands it ran, the criteria table it wrote, the lint output and
one PASS or FAIL line per check. Exits 0 when every check passes, 1 otherwise.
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
$prompt = @(
    '/formalize-spec Add a -Shout switch to greet.ps1 that prints the greeting in upper case.'
    'This is a non-interactive run: ask no questions, accept your own recommended seams, door type two-way,'
    'risk tier T0. Write the finished spec to ./spec.md and do not publish it to any issue tracker.'
) -join ' '
$agent = Invoke-ScenarioAgent -ConfigDir $config -WorkDir $fixture -Prompt $prompt -Transcript (Join-Path $Out 'agent.jsonl')

"== agent reply (claude exit $($agent.ExitCode))"
$agent.Reply
'== commands the agent ran'
$agent.Commands | ForEach-Object { "$ $_" }

$failures = [System.Collections.Generic.List[string]]::new()
$spec = Join-Path $fixture 'spec.md'
if (Test-Path -LiteralPath $spec)
{
    $table = Get-CriteriaTable -Path $spec
    '== criteria table in spec.md'
    $table.Header
    $table.Rows | ForEach-Object { '| ' + ($_ -join ' | ') + ' |' }
    if ($table.Header -notmatch '^\|\s*ID\s*\|\s*Scenario\s*\|\s*Verification run\s*\|\s*Regression test\s*\|\s*Pass condition\s*\|$')
    {
        $failures.Add("the criteria header is '$($table.Header)', not the five-column form")
    }
    if ($table.Rows.Count -eq 0) { $failures.Add('the criteria table has no rows') }
    foreach ($row in $table.Rows)
    {
        if ($row.Count -lt 5 -or $row[2] -notmatch 'greet\.ps1')
        {
            $failures.Add("$($row[0])'s Verification run does not call greet.ps1: '$($row[2])'")
        }
    }
    '== spec lint'
    & pwsh -NoProfile -File (Join-Path $Repo 'ai-agents/skills/formalize-spec/scripts/Test-SpecContract.ps1') -Path $spec
    if ($LASTEXITCODE -ne 0) { $failures.Add("the spec lint exited $LASTEXITCODE") }
}
else
{
    $failures.Add('the agent wrote no spec.md')
}

'== result'
$failures | ForEach-Object { "FAIL: $_" }
if ($failures.Count -eq 0) { 'PASS: five-column criteria, every Verification run calls greet.ps1, lint passes' }
exit ([int]($failures.Count -gt 0))
