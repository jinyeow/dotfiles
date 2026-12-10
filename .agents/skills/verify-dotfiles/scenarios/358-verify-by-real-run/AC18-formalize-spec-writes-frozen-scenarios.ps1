# Base: red "FAIL: formalize-spec wrote no scenarios/1-<slug>/ folder"
#Requires -Version 7
<#
.SYNOPSIS
AC18: /formalize-spec, run headless on a fixture repo, writes the spec's scenario folder with
frozen.sha256 as untracked files and creates no branch. Its spec has a Public surface section and a
Scenarios line with the folder and hash, and the lint passes it. Each scenario is red on main for
the reason it declares, or passes there when it declares "same". Then /to-change-plan writes the
change plan, and /critique-spec, told that the user approves, creates the build branch ref with the folder as its first commit and pushes it,
with no checkout and no new worktree, and deletes the local folder so that the branch checks out.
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
$origin = Join-Path $Out 'origin.git'
Invoke-KitGit -Path $Out -Arguments @('init', '-q', '--bare', $origin) | Out-Null
Invoke-KitGit -Path $fixture -Arguments @('remote', 'add', 'origin', $origin) | Out-Null
Invoke-KitGit -Path $fixture -Arguments @('push', '-q', 'origin', 'main') | Out-Null
$noTracker = 'There is no issue tracker: the spec is the file spec.md in the repo root, and nothing is published.'
$headless = 'This is a non-interactive run: ask no questions, decide what is left open and record each decision in the spec.'
$prompt = @(
    '/formalize-spec Add a -Shout switch to greet.ps1 that prints the greeting in upper case.'
    "The spec ID is 1. $noTracker $headless"
) -join ' '
$agent = Invoke-KitAgent -Repo $Repo -Out (Join-Path $Out 'formalize') -WorkDir $fixture -Prompt $prompt
"== formalize-spec reply (claude exit $($agent.ExitCode))"
$agent.Reply
'== commands the agent ran'
$agent.Commands | ForEach-Object { "$ $_" }

$failures = [System.Collections.Generic.List[string]]::new()
$folders = @(Get-ChildItem -LiteralPath (Join-Path $fixture '.agents/skills/verify-dotfiles/scenarios') -Directory -Filter '1-*' -ErrorAction SilentlyContinue)
$early = @(Invoke-KitGit -Path $fixture -Arguments @('for-each-ref', '--format=%(refname:short)', 'refs/heads') | Where-Object { $_ -ne 'main' })
if ($folders.Count -ne 1) { $failures.Add('formalize-spec wrote no scenarios/1-<slug>/ folder') }
else
{
    $folder = $folders[0].FullName
    $relative = ".agents/skills/verify-dotfiles/scenarios/$($folders[0].Name)"
    if ($early.Count -gt 0) { $failures.Add("formalize-spec created a branch before approval: $($early -join ', ')") }
    $tracked = @(Invoke-KitGit -Path $fixture -Arguments @('ls-files', '--', $relative))
    if ($tracked.Count -gt 0) { $failures.Add('formalize-spec committed the scenario folder before approval') }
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
    if ($specText -notmatch "(?m)^Scenarios: ``$([regex]::Escape($relative))/?`` sha256 ``$frozenHash``") { $failures.Add('spec.md has no Scenarios line with the folder and the sha256 of its frozen.sha256') }
    '== spec lint'
    & pwsh -NoProfile -File (Join-Path $Repo 'ai-agents/skills/formalize-spec/scripts/Test-SpecContract.ps1') -Path $spec
    if ($LASTEXITCODE -ne 0) { $failures.Add("the spec lint exited $LASTEXITCODE") }
    $runner = Invoke-Runner -Fixture $fixture -Spec $folders[0].Name -Commit $main
    "== runner on main $($main.Substring(0, 7)) (exit $($runner.ExitCode))"
    $runner.Output
    foreach ($script in $scripts)
    {
        $want = if ((Get-Content -LiteralPath $script.FullName -TotalCount 1) -match '^# Base: same') { 'PASS' } else { 'RED' }
        $row = $runner.Rows | Where-Object Criterion -EQ $script.BaseName
        if (-not $row -or $row.Result -ne $want) { $failures.Add("$($script.BaseName) on main is $(if ($row) { $row.Result } else { 'missing' }), not $want") }
    }

    $prompt = @(
        '/to-change-plan spec.md'
        "$noTracker $headless"
    ) -join ' '
    $planner = Invoke-KitAgent -Repo $Repo -Out (Join-Path $Out 'plan') -WorkDir $fixture -Prompt $prompt
    "== to-change-plan reply (claude exit $($planner.ExitCode))"
    $planner.Reply

    $prompt = @(
        '/critique-spec spec.md'
        "$noTracker The user has read the spec and approves it for building. $headless"
    ) -join ' '
    $critic = Invoke-KitAgent -Repo $Repo -Out (Join-Path $Out 'critique') -WorkDir $fixture -Prompt $prompt
    "== critique-spec reply (claude exit $($critic.ExitCode))"
    $critic.Reply
    '== commands the agent ran'
    $critic.Commands | ForEach-Object { "$ $_" }
    $branches = @(Invoke-KitGit -Path $fixture -Arguments @('for-each-ref', '--format=%(refname:short)', 'refs/heads') | Where-Object { $_ -ne 'main' })
    if ($branches.Count -ne 1) { $failures.Add('critique-spec created no build branch on approval') }
    else
    {
        $branch = $branches[0]
        $first = "$(Invoke-KitGit -Path $fixture -Arguments @('rev-list', '--reverse', "main..$branch") | Select-Object -First 1)"
        $added = @(if ($first) { Invoke-KitGit -Path $fixture -Arguments @('diff-tree', '--no-commit-id', '--name-only', '-r', $first) })
        "== first commit on $branch adds"
        $added
        if ($added.Count -eq 0 -or ($added | Where-Object { -not $_.StartsWith("$relative/") }))
        {
            $failures.Add("the first commit on $branch adds files outside $relative/, or nothing")
        }
        elseif ("$(Invoke-KitGit -Path $fixture -Arguments @('show', "${first}:$relative/frozen.sha256") | Out-String)".TrimEnd() -ne "$recorded".TrimEnd())
        {
            $failures.Add("the first commit's frozen.sha256 differs from the one the spec's hash covers")
        }
        $pushed = @(Invoke-KitGit -Path $origin -Arguments @('for-each-ref', '--format=%(refname:short)', "refs/heads/$branch"))
        if ($pushed.Count -ne 1) { $failures.Add("critique-spec did not push $branch to origin") }
        $head = "$(Invoke-KitGit -Path $fixture -Arguments @('branch', '--show-current'))"
        if ($head -ne 'main') { $failures.Add("critique-spec checked out '$head'; the fixture should stay on main") }
        $worktrees = @(Invoke-KitGit -Path $fixture -Arguments @('worktree', 'list', '--porcelain') | Where-Object { $_ -like 'worktree *' })
        if ($worktrees.Count -ne 1) { $failures.Add("critique-spec created a worktree: $($worktrees -join ', ')") }
        if (Test-Path -LiteralPath $folder) { $failures.Add("critique-spec left the local $relative/ folder after the push") }
        try
        {
            Invoke-KitGit -Path $fixture -Arguments @('checkout', '-q', $branch) | Out-Null
        }
        catch
        {
            $failures.Add("the build branch $branch does not check out in the fixture: $($_.Exception.Message)")
        }
    }
}
Write-ScenarioResult -Failures $failures -PassLine 'formalize-spec wrote frozen scenarios, red on main for their declared reasons, and critique-spec froze them on approval as a pushed branch ref that checks out'
