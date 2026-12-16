#Requires -Version 7
# Pester tests for the cross-platform helpers that the profile's Phase 1 environment block
# depends on: repo-root resolution (setup.sh symlinks the profile on Linux) and dark-mode
# detection (Linux has no Windows registry), plus the az tab-completer's cleanup. The profile
# runs side effects at load and cannot be dot-sourced, so the tests lift the helpers out by AST.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $profilePath = Join-Path (Split-Path $PSScriptRoot -Parent) 'powershell' 'Microsoft.PowerShell_profile.ps1'
    $script:ProfileAst = [System.Management.Automation.Language.Parser]::ParseFile($profilePath, [ref]$null, [ref]$null)
    $wanted = 'Get-DotfilesRoot', 'Get-IsDarkMode'
    $funcs = $script:ProfileAst.FindAll(
        { param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
    foreach ($fn in $funcs)
    {
        if ($fn.Name -in $wanted)
        {
            . ([scriptblock]::Create($fn.Extent.Text))
        }
    }
}

Describe 'Get-DotfilesRoot' {
    BeforeEach {
        $script:Repo = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        $script:ProfileFile = Join-Path $script:Repo 'powershell' 'Microsoft.PowerShell_profile.ps1'
        New-Item -ItemType File -Path $script:ProfileFile -Force | Out-Null
    }

    It 'returns the repo root for a profile loaded from the repo itself' {
        Get-DotfilesRoot -ProfilePath $script:ProfileFile -Existing '' | Should -BeExactly $script:Repo
    }

    It 'returns the repo root, not the link directory, for a symlinked profile' {
        $linkDir = Join-Path $TestDrive ([guid]::NewGuid().ToString('n')) 'powershell'
        New-Item -ItemType Directory -Path $linkDir -Force | Out-Null
        $link = Join-Path $linkDir 'Microsoft.PowerShell_profile.ps1'
        New-Item -ItemType SymbolicLink -Path $link -Target $script:ProfileFile | Out-Null

        Get-DotfilesRoot -ProfilePath $link -Existing '' | Should -BeExactly $script:Repo
    }

    It 'prefers an existing DOTFILES that points at a checkout' {
        $other = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        New-Item -ItemType Directory -Path (Join-Path $other 'powershell') -Force | Out-Null
        Get-DotfilesRoot -ProfilePath $script:ProfileFile -Existing $other | Should -BeExactly $other
    }

    It 'defaults -Existing to $env:DOTFILES' {
        $other = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        New-Item -ItemType Directory -Path (Join-Path $other 'powershell') -Force | Out-Null
        $saved = $env:DOTFILES
        try
        {
            $env:DOTFILES = $other
            Get-DotfilesRoot -ProfilePath $script:ProfileFile | Should -BeExactly $other
        }
        finally
        {
            $env:DOTFILES = $saved
        }
    }

    It 'ignores a stale DOTFILES that does not point at a checkout' {
        $stale = Join-Path $TestDrive 'does-not-exist'
        Get-DotfilesRoot -ProfilePath $script:ProfileFile -Existing $stale | Should -BeExactly $script:Repo
    }
}

Describe 'Get-IsDarkMode' {
    It 'returns a boolean without throwing on the current platform' {
        { $script:Result = Get-IsDarkMode } | Should -Not -Throw
        $script:Result | Should -BeOfType [bool]
    }

    It 'defaults to dark off Windows, where there is no theme registry' -Skip:$IsWindows {
        Get-IsDarkMode | Should -BeTrue
    }
}

Describe 'az native tab-completer' {
    BeforeAll {
        # Lift the -ScriptBlock passed to `Register-ArgumentCompleter -Native -CommandName az`.
        $register = $script:ProfileAst.FindAll({
                param($n)
                $n -is [System.Management.Automation.Language.CommandAst] -and
                $n.GetCommandName() -eq 'Register-ArgumentCompleter' -and
                ($n.CommandElements | Where-Object { $_.Extent.Text -eq 'az' })
            }, $true) | Select-Object -First 1
        $sbAst = $register.CommandElements |
            Where-Object { $_ -is [System.Management.Automation.Language.ScriptBlockExpressionAst] } |
            Select-Object -First 1
        $script:AzCompleter = $sbAst.ScriptBlock.GetScriptBlock()
        $script:ArgcompleteVars = 'ARGCOMPLETE_USE_TEMPFILES', '_ARGCOMPLETE_STDOUT_FILENAME', 'COMP_LINE',
        'COMP_POINT', '_ARGCOMPLETE', '_ARGCOMPLETE_SUPPRESS_SPACE', '_ARGCOMPLETE_IFS', '_ARGCOMPLETE_SHELL'
    }

    It 'removes the argcomplete env vars and the temp file even when az throws' {
        $tmp = Join-Path $TestDrive 'az-complete.tmp'
        function New-TemporaryFile { New-Item -ItemType File -Path $tmp -Force }
        function az { throw 'az failed' }
        { & $script:AzCompleter 'az' 'acc' 6 } | Should -Throw
        Test-Path -LiteralPath $tmp | Should -BeFalse
        foreach ($name in $script:ArgcompleteVars)
        {
            [Environment]::GetEnvironmentVariable($name) | Should -BeNullOrEmpty -Because $name
        }
    }
}
