# Helpers for the #358 scenarios. They live in the frozen folder, so a change to the shared
# ScenarioKit.ps1 during the build cannot change what these scenarios check.

function Invoke-KitGit
{
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string] $Path,
        [Parameter(Mandatory)] [string[]] $Arguments
    )
    $output = & git -C $Path -c user.name=scenario -c user.email=scenario@example.invalid @Arguments
    if ($LASTEXITCODE -ne 0)
    {
        throw [System.InvalidOperationException]::new("git $($Arguments -join ' ') failed in $Path with exit code $LASTEXITCODE.")
    }
    $output
}

function Write-FrozenHash
{
    <#
    .SYNOPSIS
    Writes frozen.sha256 in $Folder: one "<sha256>  <name>" line per other file, in name order,
    as sha256sum prints it. Returns the sha256 of frozen.sha256 itself.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [string] $Folder)
    $lines = Get-ChildItem -LiteralPath $Folder -File | Where-Object Name -NE 'frozen.sha256' | Sort-Object Name |
        ForEach-Object { "$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant())  $($_.Name)" }
    $frozen = Join-Path $Folder 'frozen.sha256'
    [IO.File]::WriteAllText($frozen, (($lines -join "`n") + "`n"))
    (Get-FileHash -LiteralPath $frozen -Algorithm SHA256).Hash.ToLowerInvariant()
}

function New-GreetRepo
{
    <#
    .SYNOPSIS
    Creates a git repo at $Path with greet.ps1, a Pester test for it and this checkout's
    verification skill, in one commit on main with no remote. Returns that commit.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string] $Repo,
        [Parameter(Mandatory)] [string] $Path
    )
    $skill = Join-Path $Path '.agents/skills/verify-dotfiles'
    New-Item -ItemType Directory -Path (Split-Path $skill), (Join-Path $Path 'tests') -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $Repo '.agents/skills/verify-dotfiles') -Destination $skill -Recurse
    Remove-Item -LiteralPath (Join-Path $skill 'scenarios/358-verify-by-real-run') -Recurse -Force -ErrorAction SilentlyContinue
    Set-Content -LiteralPath (Join-Path $Path 'greet.ps1') -Value @'
param([string] $Name = 'world')
"Hello, $Name"
'@
    Set-Content -LiteralPath (Join-Path $Path 'tests/greet.Tests.ps1') -Value @'
Describe 'greet.ps1' {
    It 'greets a name' { & "$PSScriptRoot/../greet.ps1" -Name Ada | Should -Be 'Hello, Ada' }
}
'@
    Invoke-KitGit -Path $Path -Arguments @('init', '-q', '-b', 'main') | Out-Null
    Invoke-KitGit -Path $Path -Arguments @('add', '-A') | Out-Null
    Invoke-KitGit -Path $Path -Arguments @('commit', '-qm', 'feat: greet') | Out-Null
    "$(Invoke-KitGit -Path $Path -Arguments @('rev-parse', 'HEAD'))"
}

function Invoke-KitAgent
{
    <#
    .SYNOPSIS
    Runs one headless Claude Code prompt in $WorkDir with the checkout's skills, saves the
    stream-json transcript, and returns the exit code, the final reply and the shell commands the
    agent ran.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string] $Repo,
        [Parameter(Mandatory)] [string] $Out,
        [Parameter(Mandatory)] [string] $WorkDir,
        [Parameter(Mandatory)] [string] $Prompt
    )
    $skills = Join-Path $Out 'config/skills'
    New-Item -ItemType Directory -Path $skills -Force | Out-Null
    foreach ($skill in Get-ChildItem -LiteralPath (Join-Path $Repo 'ai-agents/skills') -Directory)
    {
        New-Item -ItemType SymbolicLink -Path (Join-Path $skills $skill.Name) -Target $skill.FullName | Out-Null
    }
    $transcript = Join-Path $Out 'agent.jsonl'
    $saved = @{ Config = $env:CLAUDE_CONFIG_DIR; Wait = $env:CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS }
    $env:CLAUDE_CONFIG_DIR = Join-Path $Out 'config'
    $env:CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS = '0'
    Push-Location -LiteralPath $WorkDir
    try
    {
        $tools = 'Read,Write,Edit,Glob,Grep,Bash(git:*),Bash(pwsh:*),Bash(sha256sum:*),Skill'
        & timeout 1800 claude -p $Prompt --output-format stream-json --verbose --allowedTools $tools 2>&1 |
            Set-Content -LiteralPath $transcript
        $exitCode = $LASTEXITCODE
    }
    finally
    {
        Pop-Location
        $env:CLAUDE_CONFIG_DIR = $saved.Config
        $env:CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS = $saved.Wait
    }
    $events = foreach ($line in Get-Content -LiteralPath $transcript)
    {
        if ($line.StartsWith('{')) { $line | ConvertFrom-Json -Depth 50 }
    }
    $commands = foreach ($message in $events | Where-Object type -EQ 'assistant')
    {
        $message.message.content | Where-Object { $_.type -eq 'tool_use' -and $_.name -eq 'Bash' } |
            ForEach-Object { $_.input.command }
    }
    [pscustomobject]@{
        ExitCode = $exitCode
        Reply = "$(($events | Where-Object type -EQ 'result' | Select-Object -Last 1).result)"
        Commands = @($commands)
    }
}

function New-ShoutFixture
{
    <#
    .SYNOPSIS
    Creates the New-GreetRepo repo at $Path (the base), then on branch feat/1-shout a commit that
    adds the spec's scenario folder 1-shout with $Scenarios (file name to script text) and its
    frozen.sha256, then a commit that adds -Shout to greet.ps1 (the head). Returns the base and
    head commits and the scenario folder.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string] $Repo,
        [Parameter(Mandatory)] [string] $Path,
        [Parameter(Mandatory)] [hashtable] $Scenarios
    )
    $base = New-GreetRepo -Repo $Repo -Path $Path
    $skill = Join-Path $Path '.agents/skills/verify-dotfiles'
    Invoke-KitGit -Path $Path -Arguments @('checkout', '-qb', 'feat/1-shout') | Out-Null
    $folder = Join-Path $skill 'scenarios/1-shout'
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    foreach ($name in $Scenarios.Keys) { Set-Content -LiteralPath (Join-Path $folder $name) -Value $Scenarios[$name] }
    Write-FrozenHash -Folder $folder | Out-Null
    Invoke-KitGit -Path $Path -Arguments @('add', '-A') | Out-Null
    Invoke-KitGit -Path $Path -Arguments @('commit', '-qm', 'spec: scenarios for 1-shout') | Out-Null
    Set-Content -LiteralPath (Join-Path $Path 'greet.ps1') -Value @'
param([string] $Name = 'world', [switch] $Shout)
$greeting = "Hello, $Name"
if ($Shout) { $greeting.ToUpperInvariant() } else { $greeting }
'@
    Invoke-KitGit -Path $Path -Arguments @('commit', '-qam', 'feat: add -Shout') | Out-Null
    [pscustomobject]@{
        Base = "$base"
        Head = "$(Invoke-KitGit -Path $Path -Arguments @('rev-parse', 'HEAD'))"
        Folder = $folder
    }
}

function Get-ShoutScenario
{
    <#
    .SYNOPSIS
    The text of a scenario that passes when greet.ps1 -Shout prints HELLO, ADA, with the given
    Base header line.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [string] $BaseLine)
    @"
$BaseLine
param([string] `$Repo, [string] `$Out)
`$printed = & pwsh -NoProfile -File (Join-Path `$Repo 'greet.ps1') -Name Ada -Shout 2>&1
"greet.ps1 -Name Ada -Shout printed: `$printed"
if ("`$printed" -ceq 'HELLO, ADA') { 'PASS: greet.ps1 shouts'; exit 0 }
'FAIL: greet.ps1 has no -Shout'
exit 1
"@
}

function Invoke-Runner
{
    <#
    .SYNOPSIS
    Runs the fixture's scenario runner for spec $Spec on $Commit. Returns its exit code, its
    output lines and its evidence rows.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string] $Fixture,
        [Parameter(Mandatory)] [string] $Spec,
        [Parameter(Mandatory)] [string] $Commit
    )
    $verify = Join-Path $Fixture '.agents/skills/verify-dotfiles/verify.ps1'
    $output = @(& pwsh -NoProfile -File $verify scenarios -Spec $Spec -Commit $Commit 2>&1 | ForEach-Object { "$_" })
    $exitCode = $LASTEXITCODE
    $rows = foreach ($line in $output)
    {
        if ($line -match '^\|\s*(AC[^|]*?)\s*\|\s*([0-9a-f]{7,40})\s*\|\s*(-?\d+)\s*\|(.*)\|\s*(PASS|RED|FAIL)\s*\|\s*$')
        {
            [pscustomobject]@{ Criterion = $Matches[1]; Commit = $Matches[2]; Exit = [int]$Matches[3]; Key = $Matches[4].Trim(); Result = $Matches[5] }
        }
    }
    [pscustomobject]@{ ExitCode = $exitCode; Output = $output; Rows = @($rows) }
}

function Write-ScenarioResult
{
    <#
    .SYNOPSIS
    Prints one FAIL line per failure, or one PASS line, and exits 0 or 1.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.Generic.List[string]] $Failures,
        [Parameter(Mandatory)] [string] $PassLine
    )
    '== result'
    $Failures | ForEach-Object { "FAIL: $_" }
    if ($Failures.Count -eq 0) { "PASS: $PassLine" }
    exit ([int]($Failures.Count -gt 0))
}
