# Base: red "FAIL: formalize-spec created no build branch"
#Requires -Version 7
<#
.SYNOPSIS
AC18: /formalize-spec, run headless on a fixture repo, creates the build branch, commits the
spec's scenario folder with frozen.sha256 as its first commit, and writes a spec with a Public
surface section and a Scenarios line that the lint passes. Each scenario is red on main for the
reason it declares, or passes there when it declares "same".
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Kit.ps1')
$fixture = Join-Path $Out 'fixture'
$main = New-GreetRepo -Repo $Repo -Path $fixture
$prompt = @(
    '/formalize-spec Add a -Shout switch to greet.ps1 that prints the greeting in upper case.'
    'The spec ID is 1. There is no issue tracker: write the spec to spec.md in the repo root and publish nothing.'
    'This is a non-interactive run: ask no questions, decide what is left open and record each decision in the spec.'
) -join ' '
$agent = Invoke-KitAgent -Repo $Repo -Out $Out -WorkDir $fixture -Prompt $prompt
"== agent reply (claude exit $($agent.ExitCode))"
$agent.Reply
'== commands the agent ran'
$agent.Commands | ForEach-Object { "$ $_" }

$failures = [System.Collections.Generic.List[string]]::new()
$branches = @(Invoke-KitGit -Path $fixture -Arguments @('for-each-ref', '--format=%(refname:short)', 'refs/heads') | Where-Object { $_ -ne 'main' })
if ($branches.Count -ne 1) { $failures.Add('formalize-spec created no build branch') }
else
{
    $branch = $branches[0]
    $first = "$(Invoke-KitGit -Path $fixture -Arguments @('rev-list', '--reverse', "main..$branch") | Select-Object -First 1)"
    $added = @(if ($first) { Invoke-KitGit -Path $fixture -Arguments @('diff-tree', '--no-commit-id', '--name-only', '-r', $first) })
    "== first commit on $branch adds"
    $added
    $folders = @($added | ForEach-Object { if ($_ -match '^(\.agents/skills/verify-dotfiles/scenarios/1-[^/]+)/') { $Matches[1] } } | Select-Object -Unique)
    if ($folders.Count -ne 1 -or ($added | Where-Object { -not $_.StartsWith("$($folders[0])/") }))
    {
        $failures.Add('the first commit on the build branch adds files outside one scenarios/1-<slug>/ folder, or no such folder')
    }
    else
    {
        Invoke-KitGit -Path $fixture -Arguments @('checkout', '-q', $branch) | Out-Null
        $folder = Join-Path $fixture $folders[0]
        $scripts = @(Get-ChildItem -LiteralPath $folder -Filter 'AC*.ps1' | Where-Object Name -Match '^AC\d+-[a-z0-9-]+\.ps1$')
        if ($scripts.Count -eq 0) { $failures.Add('the scenario folder has no AC<n>-<slug>.ps1 script') }
        foreach ($script in $scripts)
        {
            $header = Get-Content -LiteralPath $script.FullName -TotalCount 1
            if ($header -notmatch '^# Base: (red ".+"|same)\s*$') { $failures.Add("$($script.Name) has no Base line as its first line: '$header'") }
        }
        $recorded = Get-Content -LiteralPath (Join-Path $folder 'frozen.sha256') -Raw -ErrorAction SilentlyContinue
        $copy = Join-Path $Out 'rehash'
        Copy-Item -LiteralPath $folder -Destination $copy -Recurse
        $frozenHash = Write-FrozenHash -Folder $copy
        if ($recorded -ne (Get-Content -LiteralPath (Join-Path $copy 'frozen.sha256') -Raw)) { $failures.Add('frozen.sha256 does not match the scenario files') }
        $spec = Join-Path $fixture 'spec.md'
        $specText = Get-Content -LiteralPath $spec -Raw -ErrorAction SilentlyContinue
        if ($specText -notmatch '(?m)^## Public surface\s*$') { $failures.Add('spec.md has no Public surface section') }
        if ($specText -notmatch "(?m)^Scenarios: ``$([regex]::Escape($folders[0]))/?`` sha256 ``$frozenHash``") { $failures.Add('spec.md has no Scenarios line with the folder and the sha256 of its frozen.sha256') }
        '== spec lint'
        & pwsh -NoProfile -File (Join-Path $Repo 'ai-agents/skills/formalize-spec/scripts/Test-SpecContract.ps1') -Path $spec
        if ($LASTEXITCODE -ne 0) { $failures.Add("the spec lint exited $LASTEXITCODE") }
        $runner = Invoke-Runner -Fixture $fixture -Spec (Split-Path $folders[0] -Leaf) -Commit $main
        "== runner on main $($main.Substring(0, 7)) (exit $($runner.ExitCode))"
        $runner.Output
        foreach ($script in $scripts)
        {
            $want = if ((Get-Content -LiteralPath $script.FullName -TotalCount 1) -match '^# Base: same') { 'PASS' } else { 'RED' }
            $row = $runner.Rows | Where-Object Criterion -EQ $script.BaseName
            if (-not $row -or $row.Result -ne $want) { $failures.Add("$($script.BaseName) on main is $(if ($row) { $row.Result } else { 'missing' }), not $want") }
        }
    }
}
Write-ScenarioResult -Failures $failures -PassLine 'formalize-spec committed frozen scenarios first, each red on main for its declared reason, and the spec lint passes'
