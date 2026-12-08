#Requires -Version 7
# Behavioural tests for the scenario check in .agents/skills/verify-dotfiles/verify.ps1: argument
# handling and the missing-tool path. A scenario runs a real agent, so CI never runs one.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:Verify = Join-Path (Split-Path $PSScriptRoot -Parent) '.agents/skills/verify-dotfiles/verify.ps1'
    $script:Pwsh = (Get-Process -Id $PID).Path

    function Invoke-Verify
    {
        param(
            [string[]] $Arguments,
            [string] $SearchPath = $env:PATH
        )
        $saved = $env:PATH
        $env:PATH = $SearchPath
        try
        {
            $output = & $script:Pwsh -NoProfile -File $script:Verify @Arguments 2>&1
        }
        finally
        {
            $env:PATH = $saved
        }
        [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = ($output -join "`n") }
    }
}

Describe 'verify.ps1 scenario' {
    It 'lists the scenarios when no name is given' {
        $result = Invoke-Verify @('scenario')
        $result.ExitCode | Should -Be 1
        $result.Output | Should -Match 'formalize-spec'
    }

    It 'refuses an unknown scenario and lists the known ones' {
        $result = Invoke-Verify @('scenario', 'no-such-scenario')
        $result.ExitCode | Should -Be 1
        $result.Output | Should -Match "Unknown scenario 'no-such-scenario'"
        $result.Output | Should -Match 'formalize-spec'
    }

    It 'reports a missing claude as a missing tool' {
        $searchPath = @(
            Split-Path $script:Pwsh -Parent
            Split-Path (Get-Command git).Source -Parent
        ) -join [IO.Path]::PathSeparator
        $result = Invoke-Verify -Arguments @('scenario', 'formalize-spec', '-Json') -SearchPath $searchPath
        $result.ExitCode | Should -Be 2
        $report = $result.Output | ConvertFrom-Json
        $report.Results[0].Check | Should -Be 'scenario'
        $report.Results[0].Status | Should -Be 'missing'
        $report.Results[0].Detail | Should -Match 'claude'
    }
}
