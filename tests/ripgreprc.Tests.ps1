#Requires -Version 7
# Pester tests for ripgrep/ripgreprc, run through the real rg binary with RIPGREP_CONFIG_PATH
# pointed at the repo file, as the PowerShell profile sets it.

BeforeDiscovery {
    $script:HasRg = [bool](Get-Command -Name rg -CommandType Application -ErrorAction Ignore)
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:Config = Join-Path (Split-Path $PSScriptRoot -Parent) 'ripgrep' 'ripgreprc'
    # Only the temp repo's .gitignore may decide: not the user's core.excludesFile, nor an
    # ignore file in a folder above the temp folder.
    $script:Isolate = '--no-ignore-global', '--no-ignore-parent'
}

Describe 'ripgreprc' {
    BeforeEach {
        $script:Tree = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        New-Item -ItemType Directory -Path (Join-Path $script:Tree 'bin') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $script:Tree '.gitignore') -Value 'bin/'
        Set-Content -LiteralPath (Join-Path $script:Tree 'tracked.txt') -Value 'needle'
        Set-Content -LiteralPath (Join-Path $script:Tree 'bin' 'built.txt') -Value 'needle'
        # rg reads .gitignore only inside a git repository.
        git -C $script:Tree init --quiet
        $script:SavedConfig = $env:RIPGREP_CONFIG_PATH
        $env:RIPGREP_CONFIG_PATH = $script:Config
    }

    AfterEach {
        $env:RIPGREP_CONFIG_PATH = $script:SavedConfig
    }

    It 'skips gitignored files' -Skip:(-not $script:HasRg) {
        $hits = rg @script:Isolate --files-with-matches needle $script:Tree
        $hits | Should -HaveCount 1
        $hits | Should -BeLike '*tracked.txt'
    }

    It 'finds gitignored files with --no-ignore' -Skip:(-not $script:HasRg) {
        $hits = rg @script:Isolate --no-ignore --files-with-matches needle $script:Tree
        $hits | Should -HaveCount 2
    }
}
