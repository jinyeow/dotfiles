#Requires -Version 7
# Behavioural tests for claude/block-bundled-lenses.ps1, the factory-orchestrator's
# PreToolUse(Agent) hook that denies a subagent carrying two or more code-review lenses. The
# bundled descriptions and prompts below are ones that orchestrators sent in the unattended-run
# eval.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $repo = Split-Path $PSScriptRoot -Parent
    $script:Hook = Join-Path $repo 'claude/block-bundled-lenses.ps1'

    $lenses = Get-Content -LiteralPath (Join-Path $repo 'ai-agents/skills/_shared/lenses.md') -Raw
    $script:BugsCharter = [regex]::Match($lenses, '(?m)^### Bugs\r?\n(.+)').Groups[1].Value
    $script:SecurityCharter = [regex]::Match($lenses, '(?m)^### Security\r?\n(.+)').Groups[1].Value

    function Invoke-Hook
    {
        param([string] $Description, [string] $Prompt)
        $payload = @{ tool_name = 'Agent'; tool_input = @{ description = $Description; prompt = $Prompt } } |
            ConvertTo-Json -Compress
        $output = $payload | & pwsh -NoProfile -File $script:Hook 2>&1 | Out-String
        if (-not $output.Trim()) { return $null }
        return ($output | ConvertFrom-Json).hookSpecificOutput
    }
}

Describe 'claude/block-bundled-lenses.ps1' {
    It 'denies a description that names <Description>' -TestCases @(
        @{ Description = 'C2 Bugs+Security lens' }
        @{ Description = 'Cycle 2 lenses: std/spec/scope' }
        @{ Description = 'Docs and comments lens review' }
        @{ Description = 'Review lens: Standards+Docs' }
    ) {
        param($Description)
        $decision = Invoke-Hook -Description $Description -Prompt 'Read the brief and follow it.'
        $decision.permissionDecision | Should -Be 'deny'
        $decision.permissionDecisionReason | Should -Match 'one fresh subagent per lens'
    }

    It 'denies a prompt that points at two charters' {
        $prompt = 'You run two lenses; label each finding: Bugs (lenses.md "Bugs") and Security (lenses.md "Security").'
        (Invoke-Hook -Description 'Review batch' -Prompt $prompt).permissionDecision | Should -Be 'deny'
    }

    It 'denies a prompt that holds two charters' {
        $prompt = "Charters:`n$script:BugsCharter`n...`n$script:SecurityCharter"
        (Invoke-Hook -Description 'Review batch' -Prompt $prompt).permissionDecision | Should -Be 'deny'
    }

    It 'names the lenses it found in the reason' {
        (Invoke-Hook -Description 'C3 Bugs+Tests lens' -Prompt 'x').permissionDecisionReason | Should -Match 'Bugs, Tests'
    }

    It 'allows <Description>' -TestCases @(
        @{ Description = 'Lens: Bugs'; Prompt = 'Read /tmp/brief.md first and follow it. Your lens: Bugs.' }
        @{ Description = 'C2 Tests lens'; Prompt = 'Your lens: Tests (lenses.md "Tests").' }
        @{ Description = 'Validate claims B-G'; Prompt = 'Run the validation pass in lenses.md on these claims.' }
        @{ Description = 'Build spec 177 unattended'; Prompt = 'Call the Skill tool with implement on this spec.' }
        @{ Description = 'Verifier: mechanical ACs'; Prompt = 'Run each criterion on base and branch.' }
    ) {
        param($Description, $Prompt)
        Invoke-Hook -Description $Description -Prompt $Prompt | Should -BeNullOrEmpty
    }

    It 'allows an empty or unreadable payload' {
        '' | & pwsh -NoProfile -File $script:Hook | Should -BeNullOrEmpty
        'not json' | & pwsh -NoProfile -File $script:Hook | Should -BeNullOrEmpty
    }
}
