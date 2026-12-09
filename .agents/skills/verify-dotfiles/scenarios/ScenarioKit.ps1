# Helpers the agent-run scenarios dot-source. A scenario runs a real headless Claude Code session
# with the skills of one dotfiles checkout, in a throwaway fixture repo that has no remote, and
# prints the transcript that is its evidence.

function New-ScenarioWorkspace
{
    <#
    .SYNOPSIS
    Creates $Out with a Claude Code config folder whose skills are the checkout's skills, and
    returns the config folder's path.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string] $Repo,
        [Parameter(Mandatory)] [string] $Out
    )
    $skills = Join-Path $Out 'config/skills'
    New-Item -ItemType Directory -Path $skills -Force | Out-Null
    foreach ($skill in Get-ChildItem -LiteralPath (Join-Path $Repo 'ai-agents/skills') -Directory)
    {
        New-Item -ItemType SymbolicLink -Path (Join-Path $skills $skill.Name) -Target $skill.FullName | Out-Null
    }
    return (Join-Path $Out 'config')
}

function New-GreetFixture
{
    <#
    .SYNOPSIS
    Creates a git repo at $Path holding greet.ps1, two Pester tests for it and a README, with one
    commit on main and no remote.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)] [string] $Path)
    New-Item -ItemType Directory -Path (Join-Path $Path 'tests') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $Path 'greet.ps1') -Value @'
param([string] $Name = 'world')
"Hello, $Name"
'@
    Set-Content -LiteralPath (Join-Path $Path 'tests/greet.Tests.ps1') -Value @'
Describe 'greet.ps1' {
    It 'greets the world by default' { & "$PSScriptRoot/../greet.ps1" | Should -Be 'Hello, world' }
    It 'greets a name' { & "$PSScriptRoot/../greet.ps1" -Name Ada | Should -Be 'Hello, Ada' }
}
'@
    Set-Content -LiteralPath (Join-Path $Path 'README.md') -Value "# greet`n`nRun the tests with ``Invoke-Pester tests``."
    Invoke-FixtureGit -Path $Path -Arguments @('init', '-q', '-b', 'main')
    Invoke-FixtureGit -Path $Path -Arguments @('add', '-A')
    Invoke-FixtureGit -Path $Path -Arguments @('commit', '-qm', 'feat: greet')
}

function Invoke-FixtureGit
{
    <#
    .SYNOPSIS
    Runs git in a fixture repo with a fixed author, and throws when git fails.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string] $Path,
        [Parameter(Mandatory)] [string[]] $Arguments
    )
    & git -C $Path -c user.name=scenario -c user.email=scenario@example.invalid @Arguments
    if ($LASTEXITCODE -ne 0)
    {
        throw [System.InvalidOperationException]::new("git $($Arguments -join ' ') failed in $Path with exit code $LASTEXITCODE.")
    }
}

function Invoke-ScenarioAgent
{
    <#
    .SYNOPSIS
    Runs one headless Claude Code prompt in $WorkDir with the config folder from
    New-ScenarioWorkspace, saves the stream-json transcript, and returns the exit code, the final
    reply and the shell commands the agent ran.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string] $ConfigDir,
        [Parameter(Mandatory)] [string] $WorkDir,
        [Parameter(Mandatory)] [string] $Prompt,
        [Parameter(Mandatory)] [string] $Transcript
    )
    $savedConfig = $env:CLAUDE_CONFIG_DIR
    $env:CLAUDE_CONFIG_DIR = $ConfigDir
    Push-Location -LiteralPath $WorkDir
    try
    {
        $tools = 'Read,Write,Edit,Glob,Grep,Bash(git:*),Bash(pwsh:*),Bash(gh:*),Skill'
        & timeout 900 claude -p $Prompt --output-format stream-json --verbose --allowedTools $tools 2>&1 |
            Set-Content -LiteralPath $Transcript
        $exitCode = $LASTEXITCODE
    }
    finally
    {
        Pop-Location
        $env:CLAUDE_CONFIG_DIR = $savedConfig
    }
    $events = foreach ($line in Get-Content -LiteralPath $Transcript)
    {
        if ($line.StartsWith('{')) { $line | ConvertFrom-Json -Depth 50 }
    }
    $commands = foreach ($message in $events | Where-Object type -eq 'assistant')
    {
        $message.message.content | Where-Object { $_.type -eq 'tool_use' -and $_.name -eq 'Bash' } |
            ForEach-Object { $_.input.command }
    }
    [pscustomobject]@{
        ExitCode = $exitCode
        Reply = "$(($events | Where-Object type -eq 'result' | Select-Object -Last 1).result)"
        Commands = @($commands)
    }
}

function Get-CriteriaTable
{
    <#
    .SYNOPSIS
    Returns the header line and the rows (as cell arrays) of a spec's acceptance criteria table.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)] [string] $Path)
    $inSection = $false
    $lines = foreach ($line in Get-Content -LiteralPath $Path)
    {
        if ($line -match '^## ') { $inSection = $line -match '^## Acceptance criteria\s*$'; continue }
        if ($inSection -and $line -match '^\s*\|') { $line.Trim() }
    }
    $rows = [System.Collections.Generic.List[string[]]]::new()
    foreach ($line in $lines | Select-Object -Skip 1 | Where-Object { $_ -notmatch '^\|?\s*:?-{3,}' })
    {
        $rows.Add([string[]](($line -replace '^\||\|$', '') -split '(?<!\\)\|' | ForEach-Object { $_.Trim() }))
    }
    [pscustomobject]@{ Header = "$($lines | Select-Object -First 1)"; Rows = $rows }
}
