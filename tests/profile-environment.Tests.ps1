#Requires -Version 7
# Pester tests for the cross-platform helpers that the profile's Phase 1 environment block
# depends on: repo-root resolution (setup.sh symlinks the profile on Linux) and dark-mode
# detection (Linux has no Windows registry), plus the jj push wrapper and the az tab-completer's
# cleanup. The profile runs side effects at load and cannot be dot-sourced, so the tests lift
# the helpers out by AST.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $profilePath = Join-Path (Split-Path $PSScriptRoot -Parent) 'powershell' 'Microsoft.PowerShell_profile.ps1'
    $script:ProfileAst = [System.Management.Automation.Language.Parser]::ParseFile($profilePath, [ref]$null, [ref]$null)
    $wanted = 'Get-DotfilesRoot', 'Get-IsDarkMode', 'Invoke-JjGitPush', 'rgi'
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

Describe 'rgi' {
    It 'runs rg with --no-ignore and forwards every argument' {
        function rg { $script:RgArgs = $args }
        rgi -i 'needle' src
        $script:RgArgs | Should -Be @('--no-ignore', '-i', 'needle', 'src')
    }
}

Describe 'Invoke-JjGitPush' {
    BeforeEach {
        $script:JjCalls = [System.Collections.Generic.List[string]]::new()
        $script:GitleaksArgs = $null
        $script:GitleaksInput = $null
        $script:GitleaksCwd = $null
        $script:GitleaksExit = 0
        $script:JjLogExit = 0
        $script:JjLogEmpty = $false
        $script:SavedSkip = $env:SKIP_GITLEAKS
        $env:SKIP_GITLEAKS = $null
        function jj
        {
            $script:JjCalls.Add($args -join ' ')
            $global:LASTEXITCODE = 0
            switch ($args[0])
            {
                'root' { $TestDrive }
                'log'
                {
                    $global:LASTEXITCODE = $script:JjLogExit
                    if ($script:JjLogExit -eq 0 -and -not $script:JjLogEmpty) { 'abc123'; '+password = "hunter2"' }
                }
            }
        }
        function gitleaks
        {
            $script:GitleaksArgs = $args
            $script:GitleaksInput = @($input)
            $script:GitleaksCwd = (Get-Location).Path
            $global:LASTEXITCODE = $script:GitleaksExit
        }
    }

    AfterEach {
        $env:SKIP_GITLEAKS = $script:SavedSkip
    }

    It 'scans the outgoing patches with gitleaks stdin, then pushes with the forwarded args' {
        Invoke-JjGitPush -b main --allow-new
        $script:GitleaksArgs | Should -Contain 'stdin'
        $script:GitleaksInput | Should -Contain '+password = "hunter2"'
        $script:JjCalls[-1] | Should -BeExactly 'git push -b main --allow-new'
    }

    It 'scans only commits not yet on a remote, as a git-format patch' {
        Invoke-JjGitPush
        $log = $script:JjCalls | Where-Object { $_ -like 'log *' } | Select-Object -First 1
        $log | Should -Match '--git'
        $log | Should -Match '~ ::remote_bookmarks\(\)'
    }

    It 'runs gitleaks from the repo root, so the repo .gitleaks.toml applies as in the pre-commit hook' {
        Push-Location -LiteralPath ([IO.Path]::GetTempPath())
        try
        {
            Invoke-JjGitPush
        }
        finally
        {
            Pop-Location
        }
        $script:GitleaksCwd | Should -BeExactly $TestDrive
    }

    It 'skips gitleaks and pushes when no commit is outgoing' {
        $script:JjLogEmpty = $true
        Invoke-JjGitPush
        $script:GitleaksArgs | Should -BeNullOrEmpty
        $script:JjCalls[-1] | Should -BeExactly 'git push'
    }

    It 'does not push when gitleaks reports a finding (fails closed)' {
        $script:GitleaksExit = 1
        $ErrorActionPreference = 'Continue'
        $err = Invoke-JjGitPush 2>&1
        "$err" | Should -BeLike '*gitleaks blocked the push*'
        $script:JjCalls | Should -Not -Contain 'git push'
    }

    It 'does not push when the outgoing commits cannot be listed (fails closed)' {
        $script:JjLogExit = 1
        $ErrorActionPreference = 'Continue'
        $err = Invoke-JjGitPush 2>&1
        "$err" | Should -BeLike '*could not list outgoing commits*'
        $script:JjCalls | Should -Not -Contain 'git push'
        $script:GitleaksArgs | Should -BeNullOrEmpty
    }

    It 'warns and still pushes when gitleaks is not installed (fails open)' {
        Remove-Item Function:\gitleaks
        $savedPath = $env:PATH
        try
        {
            $env:PATH = $TestDrive
            $warn = Invoke-JjGitPush 3>&1
        }
        finally
        {
            $env:PATH = $savedPath
        }
        $warn | Should -Not -BeNullOrEmpty
        $script:JjCalls[-1] | Should -BeExactly 'git push'
    }

    It 'skips the scan with SKIP_GITLEAKS=1' {
        $env:SKIP_GITLEAKS = '1'
        Invoke-JjGitPush 3>$null
        $script:GitleaksArgs | Should -BeNullOrEmpty
        $script:JjCalls[-1] | Should -BeExactly 'git push'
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
