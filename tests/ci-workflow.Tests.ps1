#Requires -Version 7
# Pester tests for the GitHub Actions workflows under .github/workflows.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $workflowDir = Join-Path (Split-Path $PSScriptRoot -Parent) '.github' 'workflows'
    $script:UsesLines = Get-ChildItem -Path $workflowDir -Filter '*.yml' |
        Select-String -Pattern '^\s*-?\s*uses:\s*(.+)$'
}

Describe 'GitHub Actions workflows' {
    It 'finds the action references' {
        $script:UsesLines | Should -Not -BeNullOrEmpty
    }

    It 'pins every action to a full commit SHA with its version tag in a comment' {
        $unpinned = $script:UsesLines |
            Where-Object { $_.Matches[0].Groups[1].Value -notmatch '^[\w.-]+/[\w./-]+@[0-9a-f]{40} # v\d+\.\d+\.\d+$' } |
            ForEach-Object { "$($_.Filename):$($_.LineNumber): $($_.Line.Trim())" }
        $unpinned | Should -BeNullOrEmpty
    }
}
