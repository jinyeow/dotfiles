#Requires -Version 7
# Pester tests for setup.ps1 argument handling. Runs the installer as a child pwsh
# in -DryRun so it never mutates the machine.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:SetupScript = Join-Path (Split-Path $PSScriptRoot -Parent) 'setup.ps1'
}

Describe 'setup.ps1 argument validation' {
    It 'shows usage guidance and exits 1 when no -Module and no -CleanBackups are given' {
        # Regression: `$Module | Select-Object -Unique` collapsed the empty-array default to
        # $null, so the `$Module.Count` guard threw under StrictMode instead of printing usage.
        $output = & pwsh -NoProfile -File $script:SetupScript -DryRun 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 1
        $output | Should -Match 'Specify -Module'
        $output | Should -Not -Match "property 'Count' cannot be found"
    }
}

Describe 'setup.ps1 -CleanBackups' -Skip:(-not $IsWindows) {
    # -DryRun keeps the run read-only: the real Documents folder is still scanned, and only
    # the temp home's backups are asserted.
    It 'prunes backups in <SubDir> beyond -KeepBackups' -ForEach @(
        @{ SubDir = '.codex\AGENTS.d'; FileName = 'commits.md' }
        @{ SubDir = '.pi\agent'; FileName = 'settings.json' }
        @{ SubDir = '.config\herdr'; FileName = 'config.toml' }
    ) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-clean-backups-' + [guid]::NewGuid())
        $dir = Join-Path $tmpHome $SubDir
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $stamps = 1..4 | ForEach-Object { '2026010{0}_120000' -f $_ }
        foreach ($stamp in $stamps)
        {
            Set-Content -Path (Join-Path $dir "$FileName.bak.$stamp") -Value 'old'
        }
        $saved = @{ USERPROFILE = $env:USERPROFILE; LOCALAPPDATA = $env:LOCALAPPDATA; XDG_CONFIG_HOME = $env:XDG_CONFIG_HOME }
        try
        {
            $env:USERPROFILE = $tmpHome
            $env:LOCALAPPDATA = $tmpHome
            $env:XDG_CONFIG_HOME = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -CleanBackups -KeepBackups 2 -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $output
            $oldest = [regex]::Escape((Join-Path $dir "$FileName.bak.$($stamps[0])"))
            $newest = [regex]::Escape((Join-Path $dir "$FileName.bak.$($stamps[3])"))
            $output | Should -Match "would remove \(count\): $oldest"
            $output | Should -Not -Match "would remove \(count\): $newest"
        }
        finally
        {
            foreach ($name in $saved.Keys) { Set-Item -Path "Env:$name" -Value $saved[$name] }
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'removes every backup that is a link and keeps the real ones' {
        # A backup that is a symlink or junction holds no content of its own, so -KeepBackups
        # does not protect it.
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-clean-link-backups-' + [guid]::NewGuid())
        $claudeDir = Join-Path $tmpHome '.claude'
        $repoFile = Join-Path $tmpHome 'repo-CLAUDE.md'
        $repoDir = Join-Path $tmpHome 'repo-AGENTS.d'
        New-Item -ItemType Directory -Path $claudeDir, $repoDir -Force | Out-Null
        Set-Content -Path $repoFile -Value 'repo'
        $realBackup = Join-Path $claudeDir 'CLAUDE.md.bak.20260101_120000'
        $fileLinkBackup = Join-Path $claudeDir 'CLAUDE.md.bak.20260102_120000'
        $dirLinkBackup = Join-Path $claudeDir 'AGENTS.d.bak.20260102_120000'
        Set-Content -Path $realBackup -Value 'old content'
        New-Item -ItemType SymbolicLink -Path $fileLinkBackup -Target $repoFile | Out-Null
        New-Item -ItemType Junction -Path $dirLinkBackup -Target $repoDir | Out-Null
        $saved = @{ USERPROFILE = $env:USERPROFILE; LOCALAPPDATA = $env:LOCALAPPDATA; XDG_CONFIG_HOME = $env:XDG_CONFIG_HOME }
        try
        {
            $env:USERPROFILE = $tmpHome
            $env:LOCALAPPDATA = $tmpHome
            $env:XDG_CONFIG_HOME = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -CleanBackups -KeepBackups 2 -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $output
            $output | Should -Match "would remove \(link\): $([regex]::Escape($fileLinkBackup))"
            $output | Should -Match "would remove \(link\): $([regex]::Escape($dirLinkBackup))"
            $output | Should -Not -Match "would remove .*$([regex]::Escape($realBackup))"
        }
        finally
        {
            foreach ($name in $saved.Keys) { Set-Item -Path "Env:$name" -Value $saved[$name] }
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'removes link backups when -KeepBackups 0 and -MaxBackupAgeDays 0 turn off pruning' {
        # Those two values keep every real backup. A link backup holds no content, so it still goes.
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-clean-links-no-prune-' + [guid]::NewGuid())
        $claudeDir = Join-Path $tmpHome '.claude'
        $repoDir = Join-Path $tmpHome 'repo-AGENTS.d'
        New-Item -ItemType Directory -Path $claudeDir, $repoDir -Force | Out-Null
        $realBackup = Join-Path $claudeDir 'CLAUDE.md.bak.20260101_120000'
        $dirLinkBackup = Join-Path $claudeDir 'AGENTS.d.bak.20260102_120000'
        Set-Content -Path $realBackup -Value 'old content'
        New-Item -ItemType Junction -Path $dirLinkBackup -Target $repoDir | Out-Null
        $saved = @{ USERPROFILE = $env:USERPROFILE; LOCALAPPDATA = $env:LOCALAPPDATA; XDG_CONFIG_HOME = $env:XDG_CONFIG_HOME }
        try
        {
            $env:USERPROFILE = $tmpHome
            $env:LOCALAPPDATA = $tmpHome
            $env:XDG_CONFIG_HOME = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -CleanBackups -KeepBackups 0 -MaxBackupAgeDays 0 -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $output
            $output | Should -Match "would remove \(link\): $([regex]::Escape($dirLinkBackup))"
            $output | Should -Not -Match "would remove .*$([regex]::Escape($realBackup))"
        }
        finally
        {
            foreach ($name in $saved.Keys) { Set-Item -Path "Env:$name" -Value $saved[$name] }
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'removes a read-only link backup and keeps its target' {
        # OneDrive can set the ReadOnly flag on a junction, and Remove-Item -Force then fails
        # with "Access denied". Get-ChildItem is mocked so the run cannot reach the real
        # Documents folder, which GetFolderPath resolves without reading USERPROFILE.
        . $script:SetupScript -Module bogus *>$null
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-clean-readonly-link-' + [guid]::NewGuid())
        $claudeDir = Join-Path $tmpHome '.claude'
        $targetDir = Join-Path $tmpHome 'repo-Profile'
        $targetFile = Join-Path $targetDir 'Set-Prompt.ps1'
        $linkBackup = Join-Path $claudeDir 'Profile.bak.20260101_120000'
        New-Item -ItemType Directory -Path $claudeDir, $targetDir -Force | Out-Null
        Set-Content -Path $targetFile -Value 'repo'
        New-Item -ItemType Junction -Path $linkBackup -Target $targetDir | Out-Null
        $link = Get-Item -LiteralPath $linkBackup -Force
        $link.Attributes = $link.Attributes -bor [IO.FileAttributes]::ReadOnly
        Mock Get-ChildItem { }
        Mock Get-ChildItem { Get-Item -LiteralPath $linkBackup -Force } -ParameterFilter { $Path -eq $claudeDir }
        $saved = @{ USERPROFILE = $env:USERPROFILE; LOCALAPPDATA = $env:LOCALAPPDATA; XDG_CONFIG_HOME = $env:XDG_CONFIG_HOME }
        try
        {
            $env:USERPROFILE = $tmpHome
            $env:LOCALAPPDATA = $tmpHome
            $env:XDG_CONFIG_HOME = $tmpHome
            Remove-OldBackups *>$null
            Test-Path -LiteralPath $linkBackup | Should -BeFalse
            Get-Content -LiteralPath $targetFile | Should -Be 'repo'
        }
        finally
        {
            foreach ($name in $saved.Keys) { Set-Item -Path "Env:$name" -Value $saved[$name] }
            $leftover = Get-Item -LiteralPath $linkBackup -Force -ErrorAction SilentlyContinue
            if ($leftover)
            {
                $leftover.Attributes = $leftover.Attributes -band -bnot [IO.FileAttributes]::ReadOnly
                [IO.Directory]::Delete($linkBackup)
            }
            [IO.Directory]::Delete($tmpHome, $true)
        }
    }

    It 'keeps a OneDrive backup that carries the reparse-point flag but is not a link' {
        # OneDrive marks synced files and folders as reparse points (LinkType is empty). They
        # hold real content. The test cannot create one, so it feeds Remove-OldBackups a fake.
        . $script:SetupScript -Module bogus *>$null
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-clean-onedrive-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $placeholder = [pscustomobject]@{
            Name = 'Profile.bak.20260101_120000'
            FullName = Join-Path $tmpHome 'Profile.bak.20260101_120000'
            PSIsContainer = $true
            Attributes = [IO.FileAttributes]::Directory -bor [IO.FileAttributes]::ReparsePoint
            LinkType = $null
        }
        Mock Get-ChildItem { $placeholder }
        Mock Remove-Item { }
        $saved = @{ USERPROFILE = $env:USERPROFILE; LOCALAPPDATA = $env:LOCALAPPDATA; XDG_CONFIG_HOME = $env:XDG_CONFIG_HOME }
        try
        {
            $env:USERPROFILE = $tmpHome
            $env:LOCALAPPDATA = $tmpHome
            $env:XDG_CONFIG_HOME = $tmpHome
            Remove-OldBackups *>$null
            Should -Invoke Remove-Item -Times 0 -Exactly
        }
        finally
        {
            foreach ($name in $saved.Keys) { Set-Item -Path "Env:$name" -Value $saved[$name] }
            # Remove-Item is mocked in this test.
            [IO.Directory]::Delete($tmpHome, $true)
        }
    }
}

Describe 'setup.ps1 Claude bootstrap boundary' {
    It 'uses the native installer and gates all Claude projection on the executable' {
        $source = Get-Content -LiteralPath $script:SetupScript -Raw
        $source | Should -Match "Invoke-RestMethod -Uri 'https://claude\.ai/install\.ps1'"
        $source | Should -Match 'irm https://claude\.ai/install\.ps1 \| iex'
        $source | Should -Match 'Claude setup stopped before configuration or projection because the CLI is unavailable'

        $installStart = $source.IndexOf('function Install-Claude')
        $installEnd = $source.IndexOf('function Install-Pi', $installStart)
        $installBody = $source.Substring($installStart, $installEnd - $installStart)
        $installBody.IndexOf('if (-not (Confirm-ClaudeCli))') | Should -BeGreaterOrEqual 0
        $installBody.IndexOf('if (-not (Confirm-ClaudeCli))') | Should -BeLessThan $installBody.IndexOf('$fileLinks = [ordered]@{')
    }

    It 'previews the native bootstrap without mutating Claude state in dry-run' {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-bootstrap-dryrun-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match '(Claude Code CLI is already installed|\[DRY RUN\] would install Claude Code CLI via)'
            Test-Path (Join-Path $tmpHome '.claude') | Should -BeFalse
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'setup.ps1 Codex bootstrap boundary' {
    It 'gates configuration and projection on the Codex executable, and never runs codex login' {
        $source = Get-Content -LiteralPath $script:SetupScript -Raw
        $source | Should -Match "Invoke-RestMethod -Uri 'https://chatgpt\.com/codex/install\.ps1'"
        $source | Should -Match 'Codex setup stopped before configuration or projection because the executable is unavailable'
        $source | Should -Not -Match '&\s*codex\s+login'

        $installStart = $source.IndexOf('function Install-Codex')
        $installEnd = $source.IndexOf('function Install-Context7', $installStart)
        $installBody = $source.Substring($installStart, $installEnd - $installStart)
        $installBody.IndexOf('if (-not (Confirm-CodexCli))') | Should -BeGreaterOrEqual 0
        $installBody.IndexOf('if (-not (Confirm-CodexCli))') | Should -BeLessThan $installBody.IndexOf('Copy-Dotfile')
    }

    It 'previews the native bootstrap without mutating Codex state in dry-run' {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-bootstrap-dryrun-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module codex -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match '(codex is already installed|\[DRY RUN\] would install Codex CLI via)'
            Test-Path (Join-Path $tmpHome '.codex') | Should -BeFalse
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'setup.ps1 Codex findings store' {
    It 'previews creating the findings store that the Codex sandbox may write' -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-store-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module codex -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match '\[DRY RUN\] would create: .*\.codex[\\/]findings-store'
            Test-Path (Join-Path $tmpHome '.codex') | Should -BeFalse
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'setup.ps1 stale Codex MCP entry removal gating' {
    BeforeAll {
        $script:ShimDir = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-mcp-shim-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $script:ShimDir -Force | Out-Null
        Set-Content -Path (Join-Path $script:ShimDir 'claude.cmd') -Value '@exit /b 0' -Encoding ASCII
    }

    AfterAll {
        Remove-Item -Path $script:ShimDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'skips the removal when the claude CLI is present but the Claude settings file is missing' -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-mcp-nosettings-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        $origPath = $env:PATH
        try
        {
            $env:USERPROFILE = $tmpHome
            $env:PATH = "$script:ShimDir$([IO.Path]::PathSeparator)$origPath"
            $output = & pwsh -NoProfile -File $script:SetupScript -Module codex -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match 'Claude settings file not found — skipping the Codex MCP cleanup'
            $output | Should -Not -Match 'would remove the stale user-scope MCP entry'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            $env:PATH = $origPath
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'previews removing the stale entry, and registers nothing, when the claude CLI and the Claude settings file are present' -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-mcp-ok-' + [guid]::NewGuid())
        $claudeDir = Join-Path $tmpHome '.claude'
        New-Item -ItemType Directory -Path $claudeDir -Force | Out-Null
        Set-Content -Path (Join-Path $claudeDir 'settings.json') -Value '{}'
        $origUP = $env:USERPROFILE
        $origPath = $env:PATH
        try
        {
            $env:USERPROFILE = $tmpHome
            $env:PATH = "$script:ShimDir$([IO.Path]::PathSeparator)$origPath"
            $output = & pwsh -NoProfile -File $script:SetupScript -Module codex -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match '\[DRY RUN\] would remove the stale user-scope MCP entry: claude mcp remove --scope user codex'
            $output | Should -Not -Match 'claude mcp add'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            $env:PATH = $origPath
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'skips the removal when the claude CLI is not on PATH' -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-mcp-noclaude-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        $origPath = $env:PATH
        # Resolve pwsh before stripping PATH down to a minimal set without claude on it — the
        # child-process launch below still needs to find pwsh.exe by full path.
        $pwshPath = (Get-Command pwsh).Source
        try
        {
            $env:USERPROFILE = $tmpHome
            $env:PATH = Join-Path $env:SystemRoot 'System32'
            $output = & $pwshPath -NoProfile -File $script:SetupScript -Module codex -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match 'claude CLI not found — skipping the Codex MCP cleanup'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            $env:PATH = $origPath
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'Resolve-CodexGuardrailBash' -Skip:(-not $IsWindows) {
    BeforeAll {
        # -Module bogus keeps the top-level script from exiting early and does no real
        # filesystem work, so it's safe to dot-source in-process to pull the resolution
        # helper into this Describe's scope without running any real install module.
        . $script:SetupScript -Module bogus *>$null
    }

    It 'resolves bash.exe next to a cmd\git.exe layout, never a System32/WindowsApps stub' {
        $gitRoot = Join-Path ([IO.Path]::GetTempPath()) ('resolve-bash-git-' + [guid]::NewGuid())
        $cmdDir = Join-Path $gitRoot 'cmd'
        $binDir = Join-Path $gitRoot 'bin'
        New-Item -ItemType Directory -Path $cmdDir, $binDir -Force | Out-Null
        $fakeGit = Join-Path $cmdDir 'git.exe'
        $fakeBash = Join-Path $binDir 'bash.exe'
        Set-Content -Path $fakeGit -Value 'stub'
        Set-Content -Path $fakeBash -Value 'stub'
        try
        {
            Mock Get-Command { [pscustomobject]@{ Source = $fakeGit } } -ParameterFilter { $Name -eq 'git' }
            $result = Resolve-CodexGuardrailBash
            $result | Should -Not -BeNullOrEmpty
            $result | Should -Match '(?i)bin[\\/]bash\.exe$'
            $result | Should -Not -Match '(?i)System32|WindowsApps'
        }
        finally
        {
            Remove-Item -Path $gitRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'returns $null when no real Git-for-Windows bash is installed anywhere' {
        Mock Get-Command { $null } -ParameterFilter { $Name -eq 'git' }
        $fakeProgramFiles = Join-Path ([IO.Path]::GetTempPath()) ('no-git-pf-' + [guid]::NewGuid())
        $origPF = $env:ProgramFiles
        $origPFx86 = ${env:ProgramFiles(x86)}
        $origLAD = $env:LocalAppData
        try
        {
            $env:ProgramFiles = $fakeProgramFiles
            ${env:ProgramFiles(x86)} = $fakeProgramFiles
            $env:LocalAppData = $fakeProgramFiles
            Resolve-CodexGuardrailBash | Should -BeNullOrEmpty
        }
        finally
        {
            $env:ProgramFiles = $origPF
            ${env:ProgramFiles(x86)} = $origPFx86
            $env:LocalAppData = $origLAD
        }
    }
}

Describe 'setup.ps1 Codex hooks.json guardrail bash resolution (Windows)' -Skip:(-not $IsWindows) {
    BeforeAll {
        # In-process (not a child pwsh) so overriding $env:USERPROFILE reliably scopes to this
        # call: a child-process boundary was found to silently reset well-known env vars like
        # $env:ProgramFiles/$env:LocalAppData back to their real machine values (verified: a
        # child `pwsh -Command` printed the real "C:\Program Files" despite the parent having
        # overridden $env:ProgramFiles first), which made the negative case unreliably pass on
        # a machine with a real Git install. Calling Install-Codex directly avoids that boundary.
        # `codex` is not guaranteed to be on a CI runner's PATH, and a real (non-dry-run) install
        # is neither hermetic nor idempotent across `It` blocks in the same job (a second real
        # install attempt fails with "Refusing to retarget junction" once the first has installed
        # it) — mock Confirm-CodexCli so Install-Codex always proceeds straight to steps 2+
        # (hooks.json merge etc.), which is what these tests actually exercise. The fake
        # $env:USERPROFILE has no .claude\settings.json, so step 5 (MCP registration) safely
        # no-ops instead of touching the real ~/.claude.json.
        . $script:SetupScript -Module bogus *>$null
        Mock Confirm-CodexCli { $true }
    }

    It 'rewrites the merged guardrail command to a resolved absolute Git-for-Windows bash path' {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-hooks-bash-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            Install-Codex *>$null
            $hooksPath = Join-Path $tmpHome '.codex\hooks.json'
            Test-Path -LiteralPath $hooksPath | Should -BeTrue
            $hooks = Get-Content -LiteralPath $hooksPath -Raw | ConvertFrom-Json
            $command = $hooks.hooks.PreToolUse[0].hooks[0].command
            $command | Should -Match '(?i)"[^"]*[\\/]bin[\\/]bash\.exe"'
            $command | Should -Not -Match '(?i)System32|WindowsApps'
            $command | Should -Match '(?i)"[^"]*block-dangerous-git\.sh"'
            # The hook fails closed (denies every git command) without its rules file beside it.
            $rulesSource = Join-Path (Split-Path $script:SetupScript -Parent) 'ai-agents\_shared\destructive-git-rules.json'
            $rulesDest = Join-Path $tmpHome '.codex\destructive-git-rules.json'
            Test-Path -LiteralPath $rulesDest | Should -BeTrue
            (Get-FileHash -LiteralPath $rulesDest).Hash | Should -Be (Get-FileHash -LiteralPath $rulesSource).Hash
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'rewrites the ai-reference-guard entry to its OWN resolved bash path, not block-dangerous-git.sh' {
        # Regression: the bash-rewrite loop used to match any `^bash\s` hook and blindly repoint
        # it to a hardcoded block-dangerous-git.sh path — this would have silently rewired
        # ai-reference-guard.sh's entry onto the wrong script (issue #219).
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-hooks-bash-airef-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            Install-Codex *>$null
            $hooksPath = Join-Path $tmpHome '.codex\hooks.json'
            $hooks = Get-Content -LiteralPath $hooksPath -Raw | ConvertFrom-Json
            $entries = @($hooks.hooks.PreToolUse)
            $airefCommand = ($entries | Where-Object { $_.hooks[0].command -match 'ai-reference-guard\.sh' }).hooks[0].command
            $airefCommand | Should -Match '(?i)"[^"]*[\\/]bin[\\/]bash\.exe"'
            $airefCommand | Should -Match '(?i)"[^"]*ai-reference-guard\.sh"'
            $airefCommand | Should -Not -Match '(?i)block-dangerous-git\.sh'
            $dangerousGitCommand = ($entries | Where-Object { $_.hooks[0].command -match 'block-dangerous-git\.sh' }).hooks[0].command
            $dangerousGitCommand | Should -Not -Match '(?i)ai-reference-guard\.sh'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'warns and skips only the guardrail PreToolUse merge when no real bash is found' {
        # The guardrail merge is skipped (a broken bash path would break every Bash call), but
        # the unrelated pwsh-based project-brain SessionStart merge does not depend on bash and
        # must still proceed — see the "merges the project-brain SessionStart entry..." test below.
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-hooks-nobash-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            Mock Resolve-CodexGuardrailBash { $null }
            $output = Install-Codex *>&1 | Out-String
            $output | Should -Match 'No Git-for-Windows bash\.exe found'
            $hooks = Get-Content -LiteralPath (Join-Path $tmpHome '.codex\hooks.json') -Raw | ConvertFrom-Json
            $hooks.hooks.PSObject.Properties.Name | Should -Not -Contain 'PreToolUse'
            # The "Merged:" summary line must not claim hooks.PreToolUse was merged when the
            # guardrail merge was actually skipped for lack of a resolvable bash.
            ($output -split "`n" | Where-Object { $_ -match 'Merged:.*hooks\.json' }) | Should -Not -Match 'hooks\.PreToolUse'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'preserves a pre-existing foreign PreToolUse entry alongside the merged guardrail entries' {
        # Two guardrail entries now merge under PreToolUse (block-dangerous-git.sh, issue #170,
        # and ai-reference-guard.sh, issue #219) — each its own entry, plus the foreign one.
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-hooks-foreign-' + [guid]::NewGuid())
        $codexDir = Join-Path $tmpHome '.codex'
        New-Item -ItemType Directory -Path $codexDir -Force | Out-Null
        $foreign = @{
            hooks = @{
                PreToolUse = @(
                    @{
                        matcher = 'Edit'
                        hooks = @(@{ type = 'command'; command = 'some-other-tool --check' })
                    }
                )
            }
        }
        ($foreign | ConvertTo-Json -Depth 10) | Set-Content -LiteralPath (Join-Path $codexDir 'hooks.json')
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            Install-Codex *>$null
            $hooks = Get-Content -LiteralPath (Join-Path $codexDir 'hooks.json') -Raw | ConvertFrom-Json
            $entries = @($hooks.hooks.PreToolUse)
            $entries.Count | Should -Be 3
            ($entries | Where-Object { $_.matcher -eq 'Edit' }).hooks[0].command | Should -Be 'some-other-tool --check'
            ($entries | Where-Object { $_.hooks[0].command -match 'block-dangerous-git\.sh' }) | Should -Not -BeNullOrEmpty
            ($entries | Where-Object { $_.hooks[0].command -match 'ai-reference-guard\.sh' }) | Should -Not -BeNullOrEmpty
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'keeps a foreign hook that shares a PreToolUse entry with a stale guardrail hook' {
        # Regression: the PreToolUse filter used to drop an entry's ENTIRE hooks array whenever
        # any one hook inside it matched a guardrail pattern, silently discarding a foreign hook
        # that happened to share the same entry (mirrors the SessionStart mixed-hook fix above).
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-hooks-pretooluse-mixed-' + [guid]::NewGuid())
        $codexDir = Join-Path $tmpHome '.codex'
        New-Item -ItemType Directory -Path $codexDir -Force | Out-Null
        $mixed = @{
            hooks = @{
                PreToolUse = @(
                    @{
                        hooks = @(
                            @{ type = 'command'; command = 'some-other-tool --check' },
                            @{ type = 'command'; command = 'bash ~/.codex/skills/git-guardrails/block-dangerous-git.sh' }
                        )
                    },
                    @{
                        hooks = @(
                            @{ type = 'command'; command = 'another-foreign-tool --scan' },
                            @{ type = 'command'; command = 'bash ~/.codex/skills/ai-reference-guard/ai-reference-guard.sh' }
                        )
                    }
                )
            }
        }
        ($mixed | ConvertTo-Json -Depth 10) | Set-Content -LiteralPath (Join-Path $codexDir 'hooks.json')
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            Install-Codex *>$null
            $hooks = Get-Content -LiteralPath (Join-Path $codexDir 'hooks.json') -Raw | ConvertFrom-Json
            $allCommands = @($hooks.hooks.PreToolUse | ForEach-Object { $_.hooks } | ForEach-Object { $_.command })
            $allCommands | Should -Contain 'some-other-tool --check'
            $allCommands | Should -Contain 'another-foreign-tool --scan'
            ($allCommands | Where-Object { $_ -match 'block-dangerous-git\.sh' }) | Should -Not -BeNullOrEmpty
            ($allCommands | Where-Object { $_ -match 'ai-reference-guard\.sh' }) | Should -Not -BeNullOrEmpty
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'preserves a pre-existing foreign SessionStart entry (herdr) alongside the merged project-brain entry' {
        # Regression: the merge contract (setup.ps1's own comment above, codex/README.md) promises
        # preserving other SessionStart entries untouched — e.g. herdr's own entry — while adding
        # this repo's project-brain SessionStart entry alongside it (issue #186).
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-hooks-sessionstart-' + [guid]::NewGuid())
        $codexDir = Join-Path $tmpHome '.codex'
        New-Item -ItemType Directory -Path $codexDir -Force | Out-Null
        $herdr = @{
            hooks = @{
                SessionStart = @(
                    @{
                        hooks = @(@{ type = 'command'; command = 'herdr integration notify' })
                    }
                )
            }
        }
        ($herdr | ConvertTo-Json -Depth 10) | Set-Content -LiteralPath (Join-Path $codexDir 'hooks.json')
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            Install-Codex *>$null
            $hooks = Get-Content -LiteralPath (Join-Path $codexDir 'hooks.json') -Raw | ConvertFrom-Json
            $entries = @($hooks.hooks.SessionStart)
            $entries.Count | Should -Be 2
            ($entries | Where-Object { $_.hooks[0].command -eq 'herdr integration notify' }) | Should -Not -BeNullOrEmpty
            $ours = $entries | Where-Object { $_.hooks[0].command -match 'session-start\.ps1' }
            $ours | Should -Not -BeNullOrEmpty
            $ours.hooks[0].command | Should -Match '(?i)"[^"]*project-brain[\\/]scripts[\\/]session-start\.ps1"'
            $ours.hooks[0].command | Should -Not -Match '~'
            ($hooks.hooks.PreToolUse | Where-Object { $_.hooks[0].command -match 'block-dangerous-git\.sh' }) | Should -Not -BeNullOrEmpty
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'keeps a foreign hook that shares a SessionStart entry with a stale project-brain hook' {
        # Regression: the filter used to drop an entry's ENTIRE hooks array whenever any one
        # hook inside it matched the project-brain pattern, silently discarding a foreign hook
        # that happened to share the same entry.
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-hooks-mixed-' + [guid]::NewGuid())
        $codexDir = Join-Path $tmpHome '.codex'
        New-Item -ItemType Directory -Path $codexDir -Force | Out-Null
        $mixed = @{
            hooks = @{
                SessionStart = @(
                    @{
                        hooks = @(
                            @{ type = 'command'; command = 'herdr integration notify' },
                            @{ type = 'command'; command = 'pwsh -NoProfile -File ~/.codex/skills/project-brain/scripts/session-start.ps1' }
                        )
                    }
                )
            }
        }
        ($mixed | ConvertTo-Json -Depth 10) | Set-Content -LiteralPath (Join-Path $codexDir 'hooks.json')
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            Install-Codex *>$null
            $hooks = Get-Content -LiteralPath (Join-Path $codexDir 'hooks.json') -Raw | ConvertFrom-Json
            $allCommands = @($hooks.hooks.SessionStart | ForEach-Object { $_.hooks } | ForEach-Object { $_.command })
            $allCommands | Should -Contain 'herdr integration notify'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'replaces rather than duplicates the project-brain SessionStart entry on re-run' {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-hooks-sessionstart-rerun-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            Install-Codex *>$null
            Install-Codex *>$null
            $hooksPath = Join-Path $tmpHome '.codex\hooks.json'
            $hooks = Get-Content -LiteralPath $hooksPath -Raw | ConvertFrom-Json
            $entries = @($hooks.hooks.SessionStart)
            $entries.Count | Should -Be 1
            $entries[0].hooks[0].command | Should -Match 'session-start\.ps1'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'merges the project-brain SessionStart entry even when no Git-for-Windows bash is found' {
        # session-start.ps1 is pwsh, not bash, and fails safe on any error — a missing guardrail
        # bash must not also block the unrelated project-brain SessionStart hook (issue #186).
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-hooks-nobash-sessionstart-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            Mock Resolve-CodexGuardrailBash { $null }
            Install-Codex *>$null
            $hooksPath = Join-Path $tmpHome '.codex\hooks.json'
            Test-Path -LiteralPath $hooksPath | Should -BeTrue
            $hooks = Get-Content -LiteralPath $hooksPath -Raw | ConvertFrom-Json
            $hooks.hooks.SessionStart[0].hooks[0].command | Should -Match 'session-start\.ps1'
            $hooks.hooks.PSObject.Properties.Name | Should -Not -Contain 'PreToolUse'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'skips only the git guardrail PreToolUse merge when destructive-git-rules.json is missing' {
        # block-dangerous-git.sh denies every git command without its rules file, so merging it
        # anyway would block all git use in Codex. The ai-reference-guard merge must still run.
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-hooks-norules-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $repoRoot = Split-Path $script:SetupScript -Parent
        $rulesSource = Join-Path $repoRoot 'ai-agents\_shared\destructive-git-rules.json'
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            # Pester 6 throws when no filtered mock matches, so other Test-Path calls pass through.
            Mock Test-Path { & (Get-Command Test-Path -CommandType Cmdlet) @PesterBoundParameters }
            Mock Test-Path -ParameterFilter { $LiteralPath -eq $rulesSource } { $false }
            $output = Install-Codex *>&1 | Out-String
            $output | Should -Match 'destructive-git-rules\.json not found'
            $hooksPath = Join-Path $tmpHome '.codex\hooks.json'
            $hooks = Get-Content -LiteralPath $hooksPath -Raw | ConvertFrom-Json
            $entries = @($hooks.hooks.PreToolUse)
            ($entries | Where-Object { $_.hooks[0].command -match 'block-dangerous-git\.sh' }) | Should -BeNullOrEmpty
            ($entries | Where-Object { $_.hooks[0].command -match 'ai-reference-guard\.sh' }) | Should -Not -BeNullOrEmpty
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'skips only the ai-reference-guard PreToolUse merge when its wordlist source is missing' {
        # ai-reference-guard.sh fails closed unconditionally without its wordlist — merging it
        # anyway would block every Codex Bash call the moment the wordlist source disappears.
        # The unrelated block-dangerous-git.sh merge must still proceed.
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-hooks-nowordlist-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $repoRoot = Split-Path $script:SetupScript -Parent
        $bannedTermsSource = Join-Path $repoRoot 'ai-agents\_shared\banned-ai-terms.txt'
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            # Pester 6 throws when no filtered mock matches, so other Test-Path calls pass through.
            Mock Test-Path { & (Get-Command Test-Path -CommandType Cmdlet) @PesterBoundParameters }
            Mock Test-Path -ParameterFilter { $LiteralPath -eq $bannedTermsSource } { $false }
            $output = Install-Codex *>&1 | Out-String
            $output | Should -Match 'ai-reference-guard\.sh or its wordlist not found'
            $hooksPath = Join-Path $tmpHome '.codex\hooks.json'
            $hooks = Get-Content -LiteralPath $hooksPath -Raw | ConvertFrom-Json
            $entries = @($hooks.hooks.PreToolUse)
            ($entries | Where-Object { $_.hooks[0].command -match 'block-dangerous-git\.sh' }) | Should -Not -BeNullOrEmpty
            ($entries | Where-Object { $_.hooks[0].command -match 'ai-reference-guard\.sh' }) | Should -BeNullOrEmpty
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'preserves both a foreign PreToolUse entry and a foreign SessionStart entry when no bash is found' {
        # Regression lock for the skip-guardrail-merge path (finding #4, issue #186 review):
        # when bash can't be resolved, the PreToolUse merge block is skipped entirely, so the
        # foreign PreToolUse entry survives untouched by construction, not via the per-hook
        # filter (that filter only runs on the SessionStart side in this scenario).
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-hooks-nobash-both-' + [guid]::NewGuid())
        $codexDir = Join-Path $tmpHome '.codex'
        New-Item -ItemType Directory -Path $codexDir -Force | Out-Null
        $foreign = @{
            hooks = @{
                PreToolUse = @(
                    @{
                        matcher = 'Edit'
                        hooks = @(@{ type = 'command'; command = 'some-other-tool --check' })
                    }
                )
                SessionStart = @(
                    @{
                        hooks = @(@{ type = 'command'; command = 'herdr integration notify' })
                    }
                )
            }
        }
        ($foreign | ConvertTo-Json -Depth 10) | Set-Content -LiteralPath (Join-Path $codexDir 'hooks.json')
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            Mock Resolve-CodexGuardrailBash { $null }
            Install-Codex *>$null
            $hooks = Get-Content -LiteralPath (Join-Path $codexDir 'hooks.json') -Raw | ConvertFrom-Json
            $preToolUse = @($hooks.hooks.PreToolUse)
            $preToolUse.Count | Should -Be 1
            $preToolUse[0].hooks[0].command | Should -Be 'some-other-tool --check'
            $sessionStart = @($hooks.hooks.SessionStart)
            ($sessionStart | Where-Object { $_.hooks[0].command -eq 'herdr integration notify' }) | Should -Not -BeNullOrEmpty
            ($sessionStart | Where-Object { $_.hooks[0].command -match 'session-start\.ps1' }) | Should -Not -BeNullOrEmpty
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'warns and skips the SessionStart merge when the project-brain source script is missing' {
        # If the tracked project-brain session-start.ps1 is missing from the repo, the skills
        # junction it depends on can never resolve — merging a SessionStart hook pointing at it
        # would silently install a broken hook every session (finding #186 review).
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-hooks-nobrainsource-' + [guid]::NewGuid())
        $codexDir = Join-Path $tmpHome '.codex'
        New-Item -ItemType Directory -Path $codexDir -Force | Out-Null
        $herdr = @{
            hooks = @{
                SessionStart = @(
                    @{
                        hooks = @(@{ type = 'command'; command = 'herdr integration notify' })
                    }
                )
            }
        }
        ($herdr | ConvertTo-Json -Depth 10) | Set-Content -LiteralPath (Join-Path $codexDir 'hooks.json')
        $repoRoot = Split-Path $script:SetupScript -Parent
        $sessionStartSource = Join-Path $repoRoot 'ai-agents\skills\project-brain\scripts\session-start.ps1'
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            # Pester 6 throws when no filtered mock matches, so other Test-Path calls pass through.
            Mock Test-Path { & (Get-Command Test-Path -CommandType Cmdlet) @PesterBoundParameters }
            Mock Test-Path -ParameterFilter { $LiteralPath -eq $sessionStartSource } { $false }
            $output = Install-Codex *>&1 | Out-String
            $output | Should -Match 'project-brain.*session-start\.ps1.*not found'
            $hooks = Get-Content -LiteralPath (Join-Path $codexDir 'hooks.json') -Raw | ConvertFrom-Json
            $entries = @($hooks.hooks.SessionStart)
            $entries.Count | Should -Be 1
            $entries[0].hooks[0].command | Should -Be 'herdr integration notify'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'replaces rather than duplicates existing guardrail entries on re-run' {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-hooks-rerun-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            Install-Codex *>$null
            Install-Codex *>$null
            $hooksPath = Join-Path $tmpHome '.codex\hooks.json'
            $hooks = Get-Content -LiteralPath $hooksPath -Raw | ConvertFrom-Json
            $entries = @($hooks.hooks.PreToolUse)
            $entries.Count | Should -Be 2
            ($entries | Where-Object { $_.hooks[0].command -match 'block-dangerous-git\.sh' }) | Should -Not -BeNullOrEmpty
            ($entries | Where-Object { $_.hooks[0].command -match 'ai-reference-guard\.sh' }) | Should -Not -BeNullOrEmpty
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'setup.ps1 pi module' {
    It 'returns before repository projection when the skills destination is unmanaged' {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-pi-unmanaged-' + [guid]::NewGuid())
        $skills = Join-Path $tmpHome '.pi\agent\skills'
        New-Item -ItemType Directory -Path (Split-Path $skills -Parent) -Force | Out-Null
        Set-Content -LiteralPath $skills -Value 'user-owned'
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module pi -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match 'Pi skills destination is unmanaged and is not a directory'
            $output | Should -Not -Match '\.pi[\\/]agent[\\/](settings\.json|extensions|prompts|themes)'
            Get-Content -LiteralPath $skills | Should -Be 'user-owned'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'previews Pi shared and native per-skill projection without mutating the home' {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-pi-dryrun-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module pi -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match '=== Pi ==='
            $output | Should -Match '(would install Pi via npm|pi is already installed)'
            $output | Should -Match 'pi[\\/]agent[\\/]settings\.json'
            foreach ($name in @('council', 'code-review'))
            {
                $output | Should -Match "pi[\\/]agent[\\/]skills[\\/]$name -> .*ai-agents[\\/]skills[\\/]$name"
            }
            Test-Path (Join-Path $tmpHome '.pi') | Should -BeFalse
            $output | Should -Not -Match "Unknown module 'pi'"
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'does not classify a link under the Claude-only historical root ai-agents\claude\skills as managed' -Skip:(-not $IsWindows) {
        # Regression for issue #71: Pi's installer (current or historical) never wrote into
        # ai-agents\claude\skills — that root belongs only to Claude's projection history. A
        # link that happens to resolve under it must stay untouched by Pi's cleanup, not be
        # silently removed as "obsolete managed".
        $repoRoot = Split-Path $script:SetupScript -Parent
        $claudeOnlySource = Join-Path $repoRoot 'ai-agents\claude\skills'
        $claudeOnlySkill = Join-Path $claudeOnlySource 'legacy-only'
        $createdParent = -not (Test-Path $claudeOnlySource)
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-pi-clauderoot-' + [guid]::NewGuid())
        $piSkills = Join-Path $tmpHome '.pi\agent\skills'
        New-Item -ItemType Directory -Path $claudeOnlySkill, $piSkills -Force | Out-Null
        $link = Join-Path $piSkills 'legacy-only'
        $origUP = $env:USERPROFILE
        try
        {
            New-Item -ItemType Junction -Path $link -Target $claudeOnlySkill -ErrorAction Stop | Out-Null
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module pi -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Not -Match 'remove obsolete Pi skill junction.*legacy-only'
            Test-Path -LiteralPath $link | Should -BeTrue
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $claudeOnlySkill -Recurse -Force -ErrorAction SilentlyContinue
            if ($createdParent) { Remove-Item -Path $claudeOnlySource -Force -ErrorAction SilentlyContinue }
        }
    }
}

Describe 'setup.ps1 Claude skill projection safety' {
    It 'preserves an unmanaged same-name skill directory' {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-unmanaged-dir-' + [guid]::NewGuid())
        $link = Join-Path $tmpHome '.claude\skills\council'
        New-Item -ItemType Directory -Path $link -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $output | Should -Match 'Preserved unmanaged Claude skill: .*\.claude[\\/]skills[\\/]council'
            $output | Should -Not -Match '\[DRY RUN\] junction .*\.claude[\\/]skills[\\/]council ->'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'projects portable and Claude-native skills plus Claude support' -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-layout-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match '\.claude\\skills\\council -> .*ai-agents\\skills\\council'
            $output | Should -Match '\.claude\\skills\\code-review -> .*ai-agents\\skills\\code-review'
            # _shared moved portable with the review skills (#115): now sourced from
            # ai-agents\skills\_shared, not the removed claude\skills\_shared, and not the
            # unrelated, still-source-only ai-agents\_shared (no `skills\` segment).
            $output | Should -Match '\.claude\\skills\\_shared -> .*ai-agents\\skills\\_shared'
            $output | Should -Not -Match '\.claude\\skills\\_shared -> .*ai-agents\\_shared'
            $output | Should -Match '\.claude\\skills\\refine-until-ready -> .*ai-agents\\skills\\refine-until-ready'
            $output | Should -Match '\.claude\\skills\\fix-findings -> .*ai-agents\\skills\\fix-findings'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'preserves an external same-name skill link' -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-external-link-' + [guid]::NewGuid())
        $foreign = Join-Path $tmpHome 'foreign-council'
        $link = Join-Path $tmpHome '.claude\skills\council'
        New-Item -ItemType Directory -Path $foreign, (Split-Path $link -Parent) -Force | Out-Null
        New-Item -ItemType Junction -Path $link -Target $foreign | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $output | Should -Match 'Preserved unmanaged Claude skill link: .*\.claude\\skills\\council'
            $output | Should -Not -Match '\[DRY RUN\] junction .*\.claude\\skills\\council ->'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'warns distinctly when a preserved unmanaged skill link target is missing (dangling)' -Skip:(-not $IsWindows) {
        # Regression for issue #67 finding 1: a junction whose target was never under a managed
        # or historical skill root (an ad-hoc/dev-worktree path) is "unmanaged — preserve", which
        # is indistinguishable from a legitimate user link even when the target no longer exists.
        # Real-world case: ~/.claude/skills/{grill-me,to-issues,to-prd} pointed at a dev-worktree
        # path deleted since commit afa79c4 and sat dangling, silently, for months.
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-dangling-link-' + [guid]::NewGuid())
        $foreignParent = Join-Path $tmpHome 'foreign-dev-worktree'
        $foreign = Join-Path $foreignParent 'council'
        $link = Join-Path $tmpHome '.claude\skills\council'
        New-Item -ItemType Directory -Path $foreign, (Split-Path $link -Parent) -Force | Out-Null
        New-Item -ItemType Junction -Path $link -Target $foreign | Out-Null
        Remove-Item -LiteralPath $foreignParent -Recurse -Force
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $output | Should -Match 'Preserved unmanaged Claude skill link \(target missing\): .*\.claude\\skills\\council'
            $output | Should -Not -Match '\[DRY RUN\] junction .*\.claude\\skills\\council ->'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'migrates a legacy claude\skills link to the current projection' -Skip:(-not $IsWindows) {
        # Released installs junctioned ~/.claude/skills/<name> at the old top-level claude\skills
        # source. Those links are repository-managed and must be replaced by the current
        # ai-agents projection, not preserved as dangling unmanaged links.
        $repoRoot = Split-Path $script:SetupScript -Parent
        $oldSource = Join-Path $repoRoot 'ai-agents\claude\skills'
        $oldSkill = Join-Path $oldSource 'council'
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-legacy-link-' + [guid]::NewGuid())
        $link = Join-Path $tmpHome '.claude\skills\council'
        New-Item -ItemType Directory -Path $oldSkill, (Split-Path $link -Parent) -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            New-Item -ItemType Junction -Path $link -Target $oldSkill -ErrorAction Stop | Out-Null
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Not -Match 'Preserved unmanaged Claude skill link: .*\.claude\\skills\\council'
            $output | Should -Match '\[DRY RUN\] junction .*\.claude\\skills\\council -> .*ai-agents\\skills\\council'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $oldSource -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'leaves a junction already pointing at the current projection untouched' -Skip:(-not $IsWindows) {
        # Idempotency: a re-run over an already-migrated home must recognize the junction as
        # current — not re-create it, and not misclassify it as an unmanaged entry.
        $repoRoot = Split-Path $script:SetupScript -Parent
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-idempotent-' + [guid]::NewGuid())
        $link = Join-Path $tmpHome '.claude\skills\council'
        New-Item -ItemType Directory -Path (Split-Path $link -Parent) -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            New-Item -ItemType Junction -Path $link -Target (Join-Path $repoRoot 'ai-agents\skills\council') -ErrorAction Stop | Out-Null
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match 'Junction:\s+.*\.claude\\skills\\council \(already current\)'
            $output | Should -Not -Match '\[DRY RUN\] junction .*\.claude\\skills\\council ->'
            $output | Should -Not -Match 'Preserved unmanaged Claude skill'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'removes an obsolete legacy claude\skills junction but preserves unmanaged entries' -Skip:(-not $IsWindows) {
        $repoRoot = Split-Path $script:SetupScript -Parent
        $oldSource = Join-Path $repoRoot 'ai-agents\claude\skills'
        $oldSkill = Join-Path $oldSource 'legacy-only'
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-legacy-obsolete-' + [guid]::NewGuid())
        $claudeSkills = Join-Path $tmpHome '.claude\skills'
        New-Item -ItemType Directory -Path $oldSkill, $claudeSkills, (Join-Path $claudeSkills 'unmanaged') -Force | Out-Null
        $oldLink = Join-Path $claudeSkills 'legacy-only'
        $origUP = $env:USERPROFILE
        try
        {
            New-Item -ItemType Junction -Path $oldLink -Target $oldSkill -ErrorAction Stop | Out-Null
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match 'remove obsolete Claude skill junction.*legacy-only'
            $output | Should -Not -Match 'remove obsolete Claude skill junction.*unmanaged'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $oldSource -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'does not classify a link under the Codex-only historical root ai-agents\codex\skills as managed' -Skip:(-not $IsWindows) {
        # Regression for issue #71: Claude's own installer (current or historical) never wrote
        # into ai-agents\codex\skills — that root belongs only to Codex's projection history.
        # A link that happens to resolve under it must stay untouched by Claude's cleanup, not
        # be silently removed as "obsolete managed".
        $repoRoot = Split-Path $script:SetupScript -Parent
        $codexOnlySource = Join-Path $repoRoot 'ai-agents\codex\skills'
        $codexOnlySkill = Join-Path $codexOnlySource 'legacy-only'
        $createdParent = -not (Test-Path $codexOnlySource)
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-codexroot-' + [guid]::NewGuid())
        $claudeSkills = Join-Path $tmpHome '.claude\skills'
        New-Item -ItemType Directory -Path $codexOnlySkill, $claudeSkills -Force | Out-Null
        $link = Join-Path $claudeSkills 'legacy-only'
        $origUP = $env:USERPROFILE
        try
        {
            New-Item -ItemType Junction -Path $link -Target $codexOnlySkill -ErrorAction Stop | Out-Null
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Not -Match 'remove obsolete Claude skill junction.*legacy-only'
            Test-Path -LiteralPath $link | Should -BeTrue
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $codexOnlySkill -Recurse -Force -ErrorAction SilentlyContinue
            if ($createdParent) { Remove-Item -Path $codexOnlySource -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'does not classify a link under a same-basename-prefix sibling root as managed' -Skip:(-not $IsWindows) {
        # Regression guard: string-prefix matching without a trailing separator would let
        # ai-agents\skills-extra be misclassified as inside ai-agents\skills. A directory
        # separator must terminate the root before the prefix counts as a match.
        $repoRoot = Split-Path $script:SetupScript -Parent
        $siblingSource = Join-Path $repoRoot 'ai-agents\skills-extra'
        $siblingSkill = Join-Path $siblingSource 'legacy-only'
        $createdParent = -not (Test-Path $siblingSource)
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-prefixguard-' + [guid]::NewGuid())
        $claudeSkills = Join-Path $tmpHome '.claude\skills'
        New-Item -ItemType Directory -Path $siblingSkill, $claudeSkills -Force | Out-Null
        $link = Join-Path $claudeSkills 'legacy-only'
        $origUP = $env:USERPROFILE
        try
        {
            New-Item -ItemType Junction -Path $link -Target $siblingSkill -ErrorAction Stop | Out-Null
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Not -Match 'remove obsolete Claude skill junction.*legacy-only'
            Test-Path -LiteralPath $link | Should -BeTrue
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $siblingSkill -Recurse -Force -ErrorAction SilentlyContinue
            if ($createdParent) { Remove-Item -Path $siblingSource -Force -ErrorAction SilentlyContinue }
        }
    }
}

Describe 'setup.ps1 Claude agent directory migration' {
    It 'uses the canonical source and documents historical-link migration' {
        $source = Get-Content -LiteralPath $script:SetupScript -Raw
        $source | Should -Match 'ai-agents\\agents'
        $source | Should -Match 'ai-agents\\shared\\agents'
        $source | Should -Match 'New-ManagedDirectoryJunction'
    }

    It 'preserves a user-owned agents directory' {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-agents-owned-' + [guid]::NewGuid())
        $agents = Join-Path $tmpHome '.claude\\agents'
        New-Item -ItemType Directory -Path $agents -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $agents 'custom.md') -Value 'user-owned'
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match 'Preserved unmanaged directory: .*[\\/]\.claude[\\/]agents'
            Get-Content -LiteralPath (Join-Path $agents 'custom.md') | Should -Be 'user-owned'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'preserves an external agents link' -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-agents-external-' + [guid]::NewGuid())
        $foreign = Join-Path $tmpHome 'foreign-agents'
        $link = Join-Path $tmpHome '.claude\\agents'
        New-Item -ItemType Directory -Path $foreign, (Split-Path $link -Parent) -Force | Out-Null
        New-Item -ItemType Junction -Path $link -Target $foreign | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $output | Should -Match 'Preserved unmanaged directory link: .*\\.claude[\\/]agents'
            $output | Should -Not -Match '\[DRY RUN\] junction .*\\.claude[\\/]agents ->'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'previews migration of a dangling historical agents link' -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-agents-historical-' + [guid]::NewGuid())
        $link = Join-Path $tmpHome '.claude\\agents'
        $historical = Join-Path (Split-Path $script:SetupScript -Parent) 'ai-agents\\shared\\agents'
        New-Item -ItemType Directory -Path (Split-Path $link -Parent) -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            New-Item -ItemType SymbolicLink -Path $link -Target $historical -ErrorAction Stop | Out-Null
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $output | Should -Match '\[DRY RUN\] junction .*\\.claude[\\/]agents -> .*ai-agents[\\/]agents'
            $output | Should -Not -Match 'Preserved unmanaged directory link'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'recognizes the original claude\agents source as a historical root' {
        # Regression for issue #67: a live machine's ~/.claude/agents junction can predate even
        # ai-agents/shared/agents — the very first agents source was claude\agents, before the
        # #54 ai-agents-module migration. That target no longer exists, so a link still pointing
        # at it must be recognized as historical (repairable), not silently preserved forever.
        $source = Get-Content -LiteralPath $script:SetupScript -Raw
        $source | Should -Match 'claude\\agents'
    }

    It 'migrates a dangling link to the original claude\agents source' -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-agents-original-' + [guid]::NewGuid())
        $link = Join-Path $tmpHome '.claude\\agents'
        $repoRoot = Split-Path $script:SetupScript -Parent
        $originalParent = Join-Path $repoRoot 'claude'
        $original = Join-Path $originalParent 'agents'
        New-Item -ItemType Directory -Path $original, (Split-Path $link -Parent) -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            New-Item -ItemType Junction -Path $link -Target $original -ErrorAction Stop | Out-Null
            Remove-Item -LiteralPath $original -Recurse -Force
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $output | Should -Match '\[DRY RUN\] junction .*\\.claude[\\/]agents -> .*ai-agents[\\/]agents'
            $output | Should -Not -Match 'Preserved unmanaged directory link'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $original -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'warns distinctly when a preserved unmanaged agents link target is missing (dangling)' -Skip:(-not $IsWindows) {
        # Sibling regression to the skill-link dangling-preserve fix (issue #67 finding 1): an
        # agents directory junction whose target was never a recognized historical root is
        # "unmanaged — preserve", indistinguishable from a legitimate user link even when the
        # target no longer exists.
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-agents-dangling-' + [guid]::NewGuid())
        $foreignParent = Join-Path $tmpHome 'foreign-dev-worktree'
        $foreign = Join-Path $foreignParent 'agents'
        $link = Join-Path $tmpHome '.claude\\agents'
        New-Item -ItemType Directory -Path $foreign, (Split-Path $link -Parent) -Force | Out-Null
        New-Item -ItemType Junction -Path $link -Target $foreign | Out-Null
        Remove-Item -LiteralPath $foreignParent -Recurse -Force
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $output | Should -Match 'Preserved unmanaged directory link \(target missing\): .*\\.claude[\\/]agents'
            $output | Should -Not -Match '\[DRY RUN\] junction .*\\.claude[\\/]agents ->'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'setup.ps1 psmux module' {
    It 'runs the psmux module in -DryRun without error and prints its section header' {
        # Isolated on a throwaway USERPROFILE, like the -Backup test below. Without this, a
        # $env:USERPROFILE/$env:HOME left empty by another test file earlier in a full `Invoke-
        # Pester -Path tests` run (setup-sh.Tests.ps1's `Remove-Item Env:\HOME` clears HOME
        # instead of restoring its prior value) leaks in: setup.ps1's non-Windows fallback is
        # `$env:USERPROFILE = $HOME`, and an empty $HOME makes that a no-op, so Join-Path still
        # throws. Pinning USERPROFILE here makes the test self-contained regardless of run order.
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-psmux-dryrun-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module psmux -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match '=== psmux'
            $output | Should -Not -Match "Unknown module 'psmux'"
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'does not forward-copy vendored plugins into a live ~/.psmux/plugins during -Backup' {
        # Regression: the plugin copy loop checked -DryRun but not -Backup, so `-Module psmux
        # -Backup` (a reverse live -> repo sync) still forward-copied repo -> live, mutating the
        # filesystem during what is supposed to be a read-from-live/write-to-repo run.
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-psmux-backup-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module psmux -Backup 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match 'Skipped \(vendored copy, no drift\)'
            (Test-Path (Join-Path $tmpHome '.psmux')) | Should -Be $false
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'setup.ps1 powershell module profile stub' {
    BeforeAll {
        $script:StubSource = Join-Path (Split-Path $PSScriptRoot -Parent) 'powershell' 'profile-stub.ps1'
    }

    It 'loads the shared profile from $env:DOTFILES' {
        $tmpRepo = Join-Path ([IO.Path]::GetTempPath()) ('setup-profile-stub-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path (Join-Path $tmpRepo 'powershell') -Force | Out-Null
        Set-Content -Path (Join-Path $tmpRepo 'powershell' 'Microsoft.PowerShell_profile.ps1') -Value '$script:SharedProfileLoaded = $true'
        $origDotfiles = $env:DOTFILES
        try
        {
            $env:DOTFILES = $tmpRepo
            $script:SharedProfileLoaded = $false
            . $script:StubSource
            $script:SharedProfileLoaded | Should -BeTrue
        }
        finally
        {
            $env:DOTFILES = $origDotfiles
            Remove-Item -Path $tmpRepo -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Context 'install (dot-sourced in -DryRun, copy mocked)' -Skip:(-not $IsWindows) {
        BeforeAll {
            . $script:SetupScript -Module bogus -DryRun *>$null
            Mock Copy-Dotfile {}
            Mock New-Junction {}
        }

        It 'copies the repo stub to the <Name> profile' -ForEach @(
            @{ Name = 'pwsh 7'; File = 'Microsoft.PowerShell_profile.ps1' }
            @{ Name = 'VSCode'; File = 'Microsoft.VSCode_profile.ps1' }
        ) {
            Install-PowerShell *>$null
            $expectedDest = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell' $File
            Should -Invoke Copy-Dotfile -Times 1 -Exactly -ParameterFilter {
                $Source -eq $script:StubSource -and $Dest -eq $expectedDest
            }
        }
    }
}

Describe 'setup.ps1 zellij/yazi -Backup mode' {
    It 'does not create the Zellij config parent directory during -Backup' {
        # Regression: the parent-dir mkdir ahead of New-Junction only checked -DryRun, not
        # -Backup, even though New-Junction itself skips entirely under -Backup — so a -Backup
        # run still mutated the filesystem by creating an otherwise-unused empty directory.
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-zellij-backup-' + [guid]::NewGuid())
        $appData = Join-Path $tmpHome 'AppData'
        $zellijParent = Join-Path $appData 'Zellij'
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP, $origAD = $env:USERPROFILE, $env:APPDATA
        try
        {
            $env:USERPROFILE = $tmpHome
            $env:APPDATA = $appData
            $output = & pwsh -NoProfile -File $script:SetupScript -Module zellij -Backup 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            # Assert on the Zellij parent specifically, not $appData: redirecting USERPROFILE to
            # $tmpHome means the child pwsh writes its own module cache to $appData\Local\Microsoft\
            # PowerShell on Windows, so $appData is not a clean signal. $appData\Zellij is exactly
            # the dir the guarded mkdir would create — the precise regression target.
            (Test-Path $zellijParent) | Should -Be $false
        }
        finally
        {
            $env:USERPROFILE = $origUP; $env:APPDATA = $origAD
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'does not create the yazi config parent directory during -Backup' {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-yazi-backup-' + [guid]::NewGuid())
        $appData = Join-Path $tmpHome 'AppData'
        $yaziParent = Join-Path $appData 'yazi'
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP, $origAD = $env:USERPROFILE, $env:APPDATA
        try
        {
            $env:USERPROFILE = $tmpHome
            $env:APPDATA = $appData
            $output = & pwsh -NoProfile -File $script:SetupScript -Module yazi -Backup 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            # Assert on the yazi parent specifically, not $appData: the child pwsh writes its own
            # module cache under $appData\Local on Windows once USERPROFILE is redirected, so only
            # $appData\yazi (the dir the guarded mkdir would create) is the precise regression target.
            (Test-Path $yaziParent) | Should -Be $false
        }
        finally
        {
            $env:USERPROFILE = $origUP; $env:APPDATA = $origAD
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'setup.ps1 dry-run directory-creation cosmetics' {
    It 'marks a not-yet-existing parent directory as [DRY RUN] rather than a bare "Created:"' {
        # Regression: Copy-Dotfile (and Install-Psmux's plugin-dir creation, covered by the
        # psmux -DryRun test above) printed "Created:    $dir" even under -DryRun, when nothing
        # was actually created — the message just lied. codex's config.toml/AGENTS.md copy is a
        # Copy-Dotfile call whose parent (~/.codex) does not exist yet in a fresh HOME.
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-dryrun-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module codex -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match '\[DRY RUN\] would create:\s+\S*\.codex\b'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'setup.ps1 codex module shared skills' {
    It 'junctions portable shared skill subdirectories into ~/.codex/skills'  -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-skills-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module codex -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            # Patterns anchor on the "link -> target" separator so `tdd` can't false-match a
            # future `tdd-something` skill (`\b` treats the hyphen as a word boundary).
            $output | Should -Match '\[DRY RUN\] junction .*\.codex\\skills\\tdd ->'
            foreach ($name in @('council', 'code-review', 'refine-until-ready', 'fix-findings', '_shared'))
            {
                $output | Should -Match "\\.codex\\skills\\$name -> .*ai-agents\\skills\\$name"
            }
            # Claude-only skills are not sourced into Codex.
            $output | Should -Not -Match '\.codex\\skills\\azure-boards-organiser ->'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'junctions only the Codex-native flavour when an ai-agents/codex skill collides with shared'  -Skip:(-not $IsWindows) {
        # A name in both sources must yield ONE junction (the codex/skills one) — junctioning
        # the shared dir first and letting the native one replace it would back up and re-create
        # the junction on every run, accumulating stale .bak.* junctions.
        $repoRoot = Split-Path $script:SetupScript -Parent
        $codexSkillsDir = Join-Path $repoRoot 'codex\skills'
        $createdParent = -not (Test-Path $codexSkillsDir)
        $fixture = Join-Path $codexSkillsDir 'tdd'
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-collision-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $fixture, $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module codex -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match '\.codex\\skills\\tdd -> .*codex\\skills\\tdd'
            $output | Should -Not -Match '\.codex\\skills\\tdd -> .*ai-agents\\skills\\tdd'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $fixture -Recurse -Force -ErrorAction SilentlyContinue
            if ($createdParent) { Remove-Item -Path $codexSkillsDir -Force -ErrorAction SilentlyContinue }
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'codex/config.toml agents table' {
    It 'defines the expected agents.* roles with well-formed multi-line descriptions' {
        # No TOML-parsing module is available in this Pester environment (verified: no
        # *toml* module in Get-Module -ListAvailable). Falling back to a regex-based
        # section-header extraction, which is not a full TOML parser but does catch the
        # failure mode this test targets: an unbalanced triple-quoted `description = """..."""`
        # block (odd `"""` count), a malformed `[agents.<name>]` header, or a role that lost
        # its whole description block.
        $repoRoot = Split-Path $script:SetupScript -Parent
        $configPath = Join-Path $repoRoot 'codex' 'config.toml'
        $content = Get-Content -LiteralPath $configPath -Raw

        $tripleQuoteCount = ([regex]::Matches($content, '"""')).Count
        $tripleQuoteCount % 2 | Should -Be 0

        $agentNames = [regex]::Matches($content, '(?m)^\[agents\.([a-zA-Z0-9_]+)\]\r?$') |
            ForEach-Object { $_.Groups[1].Value }

        $expectedAgents = @('reviewer', 'fixer')

        # Exact-multiset check: membership alone would still pass a duplicate
        # [agents.<name>] table (invalid TOML) or an unexpected extra role.
        $agentNames.Count | Should -Be $expectedAgents.Count -Because 'no duplicate or unexpected [agents.*] tables'
        ($agentNames | Select-Object -Unique).Count | Should -Be $agentNames.Count -Because 'no duplicate agent names'

        foreach ($name in $expectedAgents)
        {
            # Case-sensitive: Should -Contain is case-insensitive, which would let a
            # case-only rename (e.g. reviewer -> REVIEWER) pass here despite
            # breaking Codex's case-sensitive agent_type resolution.
            ($agentNames -ccontains $name) | Should -BeTrue -Because "agents.$name should exist with exact casing"

            # Per-role check: the block between this role's header and the next
            # `[agents.*]` header (or EOF) must contain a non-empty triple-quoted
            # description. Catches a role whose entire description block (both
            # delimiters) was deleted, which the global quote-parity count above
            # would not detect.
            $blockPattern = "(?ms)^\[agents\.$([regex]::Escape($name))\]\r?\n(.*?)(?=^\[agents\.|\z)"
            $blockMatch = [regex]::Match($content, $blockPattern)
            $blockMatch.Success | Should -BeTrue -Because "agents.$name section should exist"

            $descMatch = [regex]::Match($blockMatch.Groups[1].Value, '(?s)description\s*=\s*"""(.*?)"""')
            $descMatch.Success | Should -BeTrue -Because "agents.$name should have a description block"
            $descMatch.Groups[1].Value.Trim() | Should -Not -BeNullOrEmpty -Because "agents.$name description should not be empty"
        }
    }
}

Describe 'codex/config.toml subagent defaults' {
    It 'sets the subagent model and effort in the [agents] table, where Codex reads them' {
        # A role table ([agents.<name>]) drops unknown keys, so the defaults only work as keys
        # of the plain [agents] table.
        $repoRoot = Split-Path $script:SetupScript -Parent
        $content = Get-Content -LiteralPath (Join-Path $repoRoot 'codex' 'config.toml') -Raw

        $tables = [regex]::Matches($content, '(?m)^\[agents\]\r?$')
        $tables.Count | Should -Be 1 -Because 'exactly one [agents] table should exist'

        $block = [regex]::Match($content, '(?ms)^\[agents\]\r?\n(.*?)(?=^\[|\z)').Groups[1].Value
        $block | Should -Match '(?m)^default_subagent_model\s*=\s*"gpt-6\.1-terra"\s*(#.*)?\r?$'
        $block | Should -Match '(?m)^default_subagent_reasoning_effort\s*=\s*"medium"\s*(#.*)?\r?$'
    }
}

Describe 'codex/config.toml mcp_servers.bicep table' {
    It 'registers the bicep MCP server via dnx with the expected args' {
        $repoRoot = Split-Path $script:SetupScript -Parent
        $configPath = Join-Path $repoRoot 'codex' 'config.toml'
        $content = Get-Content -LiteralPath $configPath -Raw

        $tableMatches = [regex]::Matches($content, '(?m)^\[mcp_servers\.bicep\]\r?$')
        $tableMatches.Count | Should -Be 1 -Because 'exactly one [mcp_servers.bicep] table should exist'

        $blockPattern = '(?ms)^\[mcp_servers\.bicep\]\r?\n(.*?)(?=^\[|\z)'
        $blockMatch = [regex]::Match($content, $blockPattern)
        $blockMatch.Success | Should -BeTrue -Because 'mcp_servers.bicep section should exist'

        $commandMatch = [regex]::Match($blockMatch.Groups[1].Value, '(?m)^command\s*=\s*"([^"]*)"')
        $commandMatch.Success | Should -BeTrue -Because 'mcp_servers.bicep should set a command'
        $commandMatch.Groups[1].Value | Should -Be 'dnx'

        $argsMatch = [regex]::Match($blockMatch.Groups[1].Value, '(?m)^args\s*=\s*\[(.*?)\]')
        $argsMatch.Success | Should -BeTrue -Because 'mcp_servers.bicep should set args'
        $argsMatch.Groups[1].Value.Trim() | Should -BeExactly '"-y", "Azure.Bicep.McpServer"' -Because 'the -y flag must be present so dnx never prompts interactively and hangs MCP startup'
    }
}

Describe 'Azure MCP replaces the azure plugin (issue #268)' {
    BeforeAll {
        $script:RepoRoot = Split-Path $script:SetupScript -Parent
    }

    It 'keeps the azure plugin disabled and Azure MCP telemetry off in claude/settings.json' {
        $settings = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'claude' 'settings.json') -Raw | ConvertFrom-Json
        $settings.enabledPlugins.'azure@claude-plugins-official' | Should -BeFalse
        $settings.env.AZURE_MCP_COLLECT_TELEMETRY | Should -BeExactly 'false'
    }

    It 'previews a pinned install and a read-only, telemetry-off registration in a dry run' {
        $output = & pwsh -NoProfile -File $script:SetupScript -Module azuremcp -DryRun 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0
        $output | Should -Not -Match "Unknown module 'azuremcp'"
        $output | Should -Match 'dotnet tool install --global Azure\.Mcp --version 3\.0\.0'
        $output | Should -Match 'claude mcp add azure --scope user --transport stdio --env AZURE_MCP_COLLECT_TELEMETRY=false -- azmcp server start --read-only --namespace '
    }

    It 'gives Codex the same server args as the Claude Code registration' {
        $output = & pwsh -NoProfile -File $script:SetupScript -Module azuremcp -DryRun 2>&1 | Out-String
        $claudeArgs = [regex]::Match($output, '-- azmcp (.+?)\s*$', 'Multiline').Groups[1].Value -split ' '

        $content = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'codex' 'config.toml') -Raw
        $block = [regex]::Match($content, '(?ms)^\[mcp_servers\.azure\]\r?\n(.*?)(?=^\[|\z)').Groups[1].Value
        [regex]::Match($block, '(?m)^command\s*=\s*"([^"]*)"').Groups[1].Value | Should -Be 'azmcp'
        $codexArgs = [regex]::Matches([regex]::Match($block, '(?m)^args\s*=\s*\[(.*?)\]').Groups[1].Value, '"([^"]*)"') |
            ForEach-Object { $_.Groups[1].Value }
        $block | Should -Match '(?m)^env\s*=\s*\{\s*AZURE_MCP_COLLECT_TELEMETRY\s*=\s*"false"\s*\}'

        $claudeArgs | Should -Contain '--read-only'
        ($codexArgs -join ' ') | Should -BeExactly ($claudeArgs -join ' ')
    }

    It 'warns and skips rather than failing when the .NET toolchain is absent' {
        $emptyDir = Join-Path ([IO.Path]::GetTempPath()) ('setup-azuremcp-nopath-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $emptyDir -Force | Out-Null
        $pwshName = if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' }
        $pwshExe = Join-Path $PSHOME $pwshName
        $origPath = $env:PATH
        try
        {
            $env:PATH = $emptyDir
            $output = & $pwshExe -NoProfile -File $script:SetupScript -Module azuremcp 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match 'dotnet not found'
            $output | Should -Not -Match 'Registered Azure MCP'
        }
        finally
        {
            $env:PATH = $origPath
            Remove-Item -Path $emptyDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    # Drives the version-pin branch against a fake dotnet and claude on a stripped PATH, the same
    # shim technique as the biceptools suite.
    Context 'install and registration, driven against shimmed dotnet and claude' -Skip:(-not $IsWindows) {
        BeforeAll {
            $script:PwshExe = Join-Path $PSHOME 'pwsh.exe'

            # $InstalledVersion: '' when absent. Every call echoes its args so a test can assert
            # which subcommand ran. claude.cmd exits 0 for every call.
            function script:New-AzureMcpShim ([string]$InstalledVersion, [int]$ToolExitCode)
            {
                $dir = Join-Path ([IO.Path]::GetTempPath()) ('setup-azuremcp-shim-' + [guid]::NewGuid())
                New-Item -ItemType Directory -Path $dir -Force | Out-Null
                $listOutput = 'echo Package Id      Version      Commands'
                if ($InstalledVersion)
                {
                    $listOutput += "`r`n" + "echo azure.mcp       $InstalledVersion        azmcp"
                }
                Set-Content -Path (Join-Path $dir 'dotnet.cmd') -Encoding ASCII -Value @"
@echo off
echo SHIM-CALLED %*
if "%1"=="tool" if "%2"=="list" (
$listOutput
    exit /b 0
)
exit /b $ToolExitCode
"@
                Set-Content -Path (Join-Path $dir 'claude.cmd') -Encoding ASCII -Value "@echo off`r`necho CLAUDE-CALLED %*`r`nexit /b 0"
                return $dir
            }

            function script:Invoke-AzureMcpModule ([string]$ShimDir)
            {
                $origPath = $env:PATH
                try
                {
                    $env:PATH = $ShimDir
                    return (& $script:PwshExe -NoProfile -File $script:SetupScript -Module azuremcp 2>&1 | Out-String)
                }
                finally
                {
                    $env:PATH = $origPath
                    Remove-Item -Path $ShimDir -Recurse -Force -ErrorAction SilentlyContinue
                }
            }
        }

        It 'skips the install when the pinned version is already installed, and still registers' {
            $output = Invoke-AzureMcpModule (New-AzureMcpShim -InstalledVersion '3.0.0' -ToolExitCode 0)
            $output | Should -Match '\(already installed\)'
            $output | Should -Not -Match 'SHIM-CALLED tool (install|update)'
            $output | Should -Match 'CLAUDE-CALLED mcp add azure --scope user --transport stdio --env AZURE_MCP_COLLECT_TELEMETRY=false -- azmcp server start --read-only'
        }

        It 'moves another installed version to the pin with tool update --allow-downgrade' {
            $output = Invoke-AzureMcpModule (New-AzureMcpShim -InstalledVersion '4.0.0-beta.7' -ToolExitCode 0)
            $output | Should -Match 'SHIM-CALLED tool update --global Azure\.Mcp --version 3\.0\.0 --allow-downgrade'
        }

        It 'reports a failed install and does not register a server it could not install' {
            $output = Invoke-AzureMcpModule (New-AzureMcpShim -InstalledVersion '' -ToolExitCode 1)
            $output | Should -Match 'SHIM-CALLED tool install --global Azure\.Mcp --version 3\.0\.0'
            $output | Should -Match 'failed \(exit 1\)'
            $output | Should -Not -Match 'CLAUDE-CALLED mcp add'
        }
    }
}

Describe 'setup.ps1 bicep module (issue #168)' {
    BeforeAll {
        $script:PwshExe = Join-Path $PSHOME ($IsWindows ? 'pwsh.exe' : 'pwsh')

        # Runs the module with PATH replaced by one directory, optionally holding a fake bicep that
        # prints "Bicep CLI version <version> (test)".
        function script:Invoke-BicepModule ([string]$FakeVersion, [switch]$DryRun)
        {
            $dir = Join-Path ([IO.Path]::GetTempPath()) ('setup-bicep-' + [guid]::NewGuid())
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            if ($FakeVersion)
            {
                if ($IsWindows)
                {
                    Set-Content -Path (Join-Path $dir 'bicep.cmd') -Encoding ASCII -Value "@echo off`r`necho Bicep CLI version $FakeVersion (test)"
                }
                else
                {
                    $fake = Join-Path $dir 'bicep'
                    Set-Content -Path $fake -Value "#!/bin/sh`necho 'Bicep CLI version $FakeVersion (test)'"
                    & chmod +x $fake
                }
            }
            $origPath = $env:PATH
            try
            {
                $env:PATH = $dir
                $moduleArgs = @('-NoProfile', '-File', $script:SetupScript, '-Module', 'bicep')
                if ($DryRun) { $moduleArgs += '-DryRun' }
                return (& $script:PwshExe @moduleArgs 2>&1 | Out-String)
            }
            finally
            {
                $env:PATH = $origPath
                Remove-Item -Path $dir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    It 'only checks for the winget copy in a dry run' {
        $out = Invoke-BicepModule -DryRun
        $out | Should -Not -Match "Unknown module 'bicep'"
        $out | Should -Match '\[DRY RUN\] would check that bicep .*winget/packages\.json'
    }

    It 'warns and points at the winget list when bicep is not on PATH' {
        $out = Invoke-BicepModule
        $LASTEXITCODE | Should -Be 0
        $out | Should -Match 'bicep not found .*winget[\\/]packages\.ps1'
    }

    It 'reports the version of the bicep it finds' {
        $out = Invoke-BicepModule -FakeVersion '9.8.7'
        $out | Should -Match 'Bicep CLI: Bicep CLI version 9\.8\.7'
    }
}

Describe 'setup.ps1 azurecli module (issue #167)' {
    BeforeAll {
        $script:PwshExe = Join-Path $PSHOME ($IsWindows ? 'pwsh.exe' : 'pwsh')

        # Runs the module with PATH replaced by one directory, optionally holding a fake az that
        # logs each call: `extension show` exits $ExtRc, `config get` prints $BicepValue (or fails
        # when it is empty), and every other call exits $Rc.
        function script:Invoke-AzureCliModule ([switch]$WithAz, [int]$ExtRc = 1, [string]$BicepValue = '', [int]$Rc = 0, [switch]$DryRun)
        {
            $dir = Join-Path ([IO.Path]::GetTempPath()) ('setup-azurecli-' + [guid]::NewGuid())
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            $log = Join-Path $dir 'az.log'
            if ($WithAz)
            {
                if ($IsWindows)
                {
                    Set-Content -Path (Join-Path $dir 'az.cmd') -Encoding ASCII -Value @"
@echo off
echo %*>>"$log"
if "%1"=="extension" if "%2"=="show" exit /b $ExtRc
if "%1"=="config" if "%2"=="get" goto configget
exit /b $Rc
:configget
if "$BicepValue"=="" exit /b 1
echo $BicepValue
exit /b 0
"@
                }
                else
                {
                    $fake = Join-Path $dir 'az'
                    Set-Content -Path $fake -Value @"
#!/bin/sh
echo "`$*" >> '$log'
case "`$1 `$2" in
    "extension show") exit $ExtRc ;;
    "config get") if [ -n '$BicepValue' ]; then echo '$BicepValue'; exit 0; fi; exit 1 ;;
    *) exit $Rc ;;
esac
"@
                    & chmod +x $fake
                }
            }
            $origPath = $env:PATH
            try
            {
                $env:PATH = $dir
                $moduleArgs = @('-NoProfile', '-File', $script:SetupScript, '-Module', 'azurecli')
                if ($DryRun) { $moduleArgs += '-DryRun' }
                $out = & $script:PwshExe @moduleArgs 2>&1 | Out-String
                $calls = @(if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log | ForEach-Object { $_.Trim() } })
                return [PSCustomObject]@{ ExitCode = $LASTEXITCODE; Output = $out; Calls = $calls }
            }
            finally
            {
                $env:PATH = $origPath
                Remove-Item -Path $dir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    It 'previews the checks and calls nothing in a dry run' {
        $r = Invoke-AzureCliModule -WithAz -DryRun
        $r.Output | Should -Not -Match "Unknown module 'azurecli'"
        $r.Output | Should -Match '\[DRY RUN\] would check that az .*winget/packages\.json.*add the azure-devops az extension.*bicep\.use_binary_from_path=true'
        $r.Calls | Should -BeNullOrEmpty
    }

    It 'warns and points at the winget list when az is not on PATH' {
        $r = Invoke-AzureCliModule
        $r.ExitCode | Should -Be 0
        $r.Output | Should -Match 'az not found .*winget[\\/]packages\.ps1'
    }

    It 'adds the extension and sets the bicep option when neither is in place' {
        $r = Invoke-AzureCliModule -WithAz -ExtRc 1 -BicepValue ''
        $r.Calls | Should -Contain 'extension add --name azure-devops --only-show-errors'
        $r.Calls | Should -Contain 'config set bicep.use_binary_from_path=true --only-show-errors'
        $r.Output | Should -Match 'az extension: added azure-devops'
        $r.Output | Should -Match 'bicep\.use_binary_from_path: set to true'
    }

    It 'changes nothing when both are already in place' {
        $r = Invoke-AzureCliModule -WithAz -ExtRc 0 -BicepValue 'true'
        @($r.Calls | Where-Object { $_ -match '^(extension add|config set)' }) | Should -BeNullOrEmpty
        $r.Output | Should -Match 'azure-devops \(already installed\)'
        $r.Output | Should -Match 'bicep\.use_binary_from_path: true \(already set\)'
    }

    It 'reports a failed az call without failing the run' {
        $r = Invoke-AzureCliModule -WithAz -ExtRc 1 -BicepValue '' -Rc 1
        $r.ExitCode | Should -Be 0
        $r.Output | Should -Match 'az extension add --name azure-devops failed \(exit 1\)'
        $r.Output | Should -Match 'az config set bicep\.use_binary_from_path=true failed \(exit 1\)'
    }
}

Describe 'setup.ps1 Codex skill migration' {
    It 'previews removal of obsolete managed Codex skill junctions but preserves unmanaged entries' -Skip:(-not $IsWindows) {
        # ai-agents\codex\skills is Codex's own former native-skills root (issue #71) — the root
        # that is actually historical for Codex's installer, unlike ai-agents\claude\skills.
        $repoRoot = Split-Path $script:SetupScript -Parent
        $oldSource = Join-Path $repoRoot 'ai-agents\codex\skills'
        $oldSkill = Join-Path $oldSource 'legacy-only'
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-migration-' + [guid]::NewGuid())
        $codexSkills = Join-Path $tmpHome '.codex\skills'
        New-Item -ItemType Directory -Path $oldSkill, $codexSkills, (Join-Path $codexSkills 'unmanaged') -Force | Out-Null
        $oldLink = Join-Path $codexSkills 'legacy-only'
        $origUP = $env:USERPROFILE
        try
        {
            New-Item -ItemType Junction -Path $oldLink -Target $oldSkill -ErrorAction Stop | Out-Null
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module codex -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match 'remove obsolete Codex skill junction.*legacy-only'
            $output | Should -Not -Match 'remove obsolete Codex skill junction.*unmanaged'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $oldSource -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'does not classify a link under the Claude-only historical root ai-agents\claude\skills as managed' -Skip:(-not $IsWindows) {
        # Regression for issue #71: Codex's installer (current or historical) never wrote into
        # ai-agents\claude\skills — that root belongs only to Claude's projection history. A
        # link that happens to resolve under it must stay untouched by Codex's cleanup, not be
        # silently removed as "obsolete managed".
        $repoRoot = Split-Path $script:SetupScript -Parent
        $claudeOnlySource = Join-Path $repoRoot 'ai-agents\claude\skills'
        $claudeOnlySkill = Join-Path $claudeOnlySource 'legacy-only'
        $createdParent = -not (Test-Path $claudeOnlySource)
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-clauderoot-' + [guid]::NewGuid())
        $codexSkills = Join-Path $tmpHome '.codex\skills'
        New-Item -ItemType Directory -Path $claudeOnlySkill, $codexSkills -Force | Out-Null
        $link = Join-Path $codexSkills 'legacy-only'
        $origUP = $env:USERPROFILE
        try
        {
            New-Item -ItemType Junction -Path $link -Target $claudeOnlySkill -ErrorAction Stop | Out-Null
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module codex -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Not -Match 'remove obsolete Codex skill junction.*legacy-only'
            Test-Path -LiteralPath $link | Should -BeTrue
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $claudeOnlySkill -Recurse -Force -ErrorAction SilentlyContinue
            if ($createdParent) { Remove-Item -Path $claudeOnlySource -Force -ErrorAction SilentlyContinue }
        }
    }
}

Describe 'setup.ps1 claude module output styles' {
    It 'junctions claude/output-styles into ~/.claude/output-styles' -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-styles-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match '\[DRY RUN\] junction .*\.claude\\output-styles'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'setup.ps1 claude module AGENTS.d' {
    It 'junctions ai-agents/AGENTS.d into ~/.claude/AGENTS.d' -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-agentsd-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match '\[DRY RUN\] junction .*\.claude\\AGENTS\.d'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'setup.ps1 claude module obsolete file links (issue #292)' {
    # Symlink creation needs Developer Mode or elevation. Probe in the Describe body so the
    # result exists when Pester evaluates each It's -Skip during discovery.
    $script:CanCreateSymlink = $false
    $probeDir = Join-Path ([IO.Path]::GetTempPath()) ('setup-symlink-probe-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $probeDir -Force | Out-Null
    try
    {
        New-Item -ItemType SymbolicLink -Path (Join-Path $probeDir 'link') -Target $probeDir -ErrorAction Stop | Out-Null
        $script:CanCreateSymlink = $true
    }
    catch
    {
        $script:CanCreateSymlink = $false
    }
    finally
    {
        Remove-Item -Path $probeDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    BeforeAll {
        $script:RepoRoot = Split-Path $script:SetupScript -Parent
    }

    BeforeEach {
        $script:TmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-claude-obsolete-links-' + [guid]::NewGuid())
        $script:ClaudeDir = Join-Path $script:TmpHome '.claude'
        $script:Foreign = Join-Path $script:TmpHome 'foreign-hook.ps1'
        New-Item -ItemType Directory -Path $script:ClaudeDir -Force | Out-Null
        Set-Content -Path $script:Foreign -Value 'foreign' -Encoding UTF8
        # A hook the repo no longer has: the link dangles, as ~/.claude/inject-handoff.ps1 did.
        $script:RetiredLink = Join-Path $script:ClaudeDir 'retired-hook.ps1'
        $script:ForeignLink = Join-Path $script:ClaudeDir 'foreign-hook.ps1'
        $script:DirLink = Join-Path $script:ClaudeDir 'retired-dir'
        # Runs only for the Its below, which are skipped when symlinks cannot be created.
        New-Item -ItemType SymbolicLink -Path $script:RetiredLink -Target (Join-Path $script:RepoRoot 'claude\retired-hook.ps1') | Out-Null
        New-Item -ItemType SymbolicLink -Path $script:ForeignLink -Target $script:Foreign | Out-Null
        # Directory links into the repo (AGENTS.d, agents, output-styles) have their own handling.
        # A directory symlink, since junctions exist only on Windows.
        New-Item -ItemType SymbolicLink -Path $script:DirLink -Target (Join-Path $script:RepoRoot 'ai-agents' 'AGENTS.d') | Out-Null
    }
    AfterEach {
        Remove-Item -Path $script:TmpHome -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'reports the obsolete repo link under -DryRun and leaves the rest' -Skip:(-not ($IsWindows -and $script:CanCreateSymlink)) {
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $script:TmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module claude -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $output
            $output | Should -Match '\[DRY RUN\] remove obsolete Claude file link: .*\.claude\\retired-hook\.ps1'
            $output | Should -Not -Match 'obsolete Claude file link: .*foreign-hook\.ps1'
            $output | Should -Not -Match 'obsolete Claude file link: .*retired-dir'
            $output | Should -Not -Match 'obsolete Claude file link: .*settings\.json'
            (Get-Item -LiteralPath $script:RetiredLink -Force) | Should -Not -BeNullOrEmpty
        }
        finally
        {
            $env:USERPROFILE = $origUP
        }
    }

    It 'removes only the obsolete repo file link' -Skip:(-not $script:CanCreateSymlink) {
        . $script:SetupScript -Module bogus *>$null
        $managedRoots = @((Join-Path $script:RepoRoot 'claude'), (Join-Path $script:RepoRoot 'ai-agents'))

        Remove-ObsoleteManagedFileLinks -Dir $script:ClaudeDir -DesiredNames @('settings.json') -ManagedRoots $managedRoots -Runtime 'Claude' *>$null

        (Get-Item -LiteralPath $script:RetiredLink -Force -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
        (Get-Item -LiteralPath $script:ForeignLink -Force) | Should -Not -BeNullOrEmpty
        (Get-Item -LiteralPath $script:DirLink -Force) | Should -Not -BeNullOrEmpty
    }
}

Describe 'setup.ps1 pi module AGENTS.d (issue #218)' {
    It 'junctions ai-agents/AGENTS.d into ~/.pi/agent/AGENTS.d' -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-pi-agentsd-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module pi -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match '\[DRY RUN\] junction .*\.pi\\agent\\AGENTS\.d'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'setup.ps1 codex module AGENTS.d' {
    It 'copies each ai-agents/AGENTS.d file into ~/.codex/AGENTS.d' -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-codex-agentsd-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module codex -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match '\[DRY RUN\] copy .*ai-agents\\AGENTS\.d\\git-worktrees\.md .*\.codex\\AGENTS\.d\\git-worktrees\.md'
            $output | Should -Match '\[DRY RUN\] copy .*ai-agents\\AGENTS\.d\\project-brain\.md .*\.codex\\AGENTS\.d\\project-brain\.md'
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'setup.ps1 herdr module' {
    It 'dry-run links config.toml and, when herdr + an agent are present, wires the integration' {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-herdr-dryrun-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module herdr -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match '\[DRY RUN\] symlink .*herdr[\\/]config\.toml'
            # The agent-integration wiring only runs when herdr itself is on PATH; assert its
            # dry-run line only then, so CI (which has no herdr) still exercises the symlink path.
            if (Get-Command -Name herdr -ErrorAction Ignore)
            {
                foreach ($agent in @('claude', 'codex'))
                {
                    if (Get-Command -Name $agent -ErrorAction Ignore)
                    {
                        $output | Should -Match "\[DRY RUN\] herdr integration install $agent"
                    }
                }
            }
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'setup.ps1 langservers module' {
    It 'names all three npm language-server packages in a dry run' {
        # The dry run must state which packages this module OWNS, not what this machine happens
        # to have — the per-binary presence check lives after the -DryRun branch on purpose, so
        # this assertion stays deterministic once the servers are actually installed here.
        $output = & pwsh -NoProfile -File $script:SetupScript -Module langservers -DryRun 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0
        $output | Should -Match 'volta install vscode-langservers-extracted'
        $output | Should -Match 'volta install yaml-language-server'
        $output | Should -Match 'volta install azure-pipelines-language-server'
        $output | Should -Not -Match "Unknown module 'langservers'"
    }

    It 'warns and skips rather than failing when the Node toolchain manager is absent' {
        # Simulating a missing toolchain means REPLACING PATH with an empty directory, not
        # shimming something into it (you cannot shim absence). pwsh itself then no longer
        # resolves from PATH, so the child is launched by absolute path from $PSHOME.
        $emptyDir = Join-Path ([IO.Path]::GetTempPath()) ('setup-langservers-nopath-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $emptyDir -Force | Out-Null
        $pwshName = if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' }
        $pwshExe = Join-Path $PSHOME $pwshName
        $origPath = $env:PATH
        try
        {
            $env:PATH = $emptyDir
            $output = & $pwshExe -NoProfile -File $script:SetupScript -Module langservers 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match 'volta not found'
        }
        finally
        {
            $env:PATH = $origPath
            Remove-Item -Path $emptyDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    # The two tests above both return before the install loop (one at the -DryRun branch, one at
    # the volta guard), so without these the loop itself — the package/binary pairing, the
    # already-installed skip, and the per-package exit-code check — is never executed by the suite.
    # Driven against a fake `volta` on a stripped PATH, the same shim technique tests/psmux.Tests.ps1
    # uses for save.ps1. Stripping PATH also hides the real language-server binaries, so the
    # presence check falls through to the install branch on a machine where they ARE installed.
    Context 'install loop, driven against a shimmed volta' -Skip:(-not $IsWindows) {
        BeforeAll {
            $script:PwshExe = Join-Path $PSHOME 'pwsh.exe'
            $script:Packages = @(
                'vscode-langservers-extracted'
                'yaml-language-server'
                'azure-pipelines-language-server'
            )

            # Writes a volta.cmd that exits with $ExitCode and echoes the args it was handed, so a
            # test can assert WHICH package each invocation got, not merely that something ran.
            # Must be declared `function script:` inside BeforeAll — a bare `function` in a Context
            # body is not in scope for its It blocks under Pester 5.
            function script:New-VoltaShim ([int]$ExitCode)
            {
                $dir = Join-Path ([IO.Path]::GetTempPath()) ('setup-langservers-shim-' + [guid]::NewGuid())
                New-Item -ItemType Directory -Path $dir -Force | Out-Null
                Set-Content -Path (Join-Path $dir 'volta.cmd') -Encoding ASCII -Value @"
@echo off
echo SHIM-CALLED %*
exit /b $ExitCode
"@
                return $dir
            }
        }

        It 'installs each package by name and reports success when volta exits 0' {
            $shimDir = New-VoltaShim -ExitCode 0
            $origPath = $env:PATH
            try
            {
                $env:PATH = $shimDir
                $output = & $script:PwshExe -NoProfile -File $script:SetupScript -Module langservers 2>&1 | Out-String
                $LASTEXITCODE | Should -Be 0
                foreach ($package in $script:Packages)
                {
                    $output | Should -Match "SHIM-CALLED install $([regex]::Escape($package))"
                    $output | Should -Match "installed $([regex]::Escape($package))"
                }
                $output | Should -Not -Match 'failed \(exit'
            }
            finally
            {
                $env:PATH = $origPath
                Remove-Item -Path $shimDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        It 'reports each package that fails rather than reporting overall success' {
            # Story 14: a partial failure must be visible. A non-zero volta exit has to reach the
            # else branch and name the package — not be swallowed, and not abort the remaining ones.
            $shimDir = New-VoltaShim -ExitCode 1
            $origPath = $env:PATH
            try
            {
                $env:PATH = $shimDir
                $output = & $script:PwshExe -NoProfile -File $script:SetupScript -Module langservers 2>&1 | Out-String
                foreach ($package in $script:Packages)
                {
                    $output | Should -Match "volta install $([regex]::Escape($package)) failed \(exit 1\)"
                }
                $output | Should -Not -Match 'Language server: installed'
            }
            finally
            {
                $env:PATH = $origPath
                Remove-Item -Path $shimDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
}

Describe 'setup.ps1 biceptools module' {
    It 'names the dotnet global tool package in a dry run' {
        $output = & pwsh -NoProfile -File $script:SetupScript -Module biceptools -DryRun 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0
        $output | Should -Match 'dotnet tool install --global Azure\.Bicep\.LangServer'
        $output | Should -Not -Match "Unknown module 'biceptools'"
    }

    It 'warns and skips rather than failing when the .NET toolchain is absent' {
        # Simulating a missing toolchain means REPLACING PATH with an empty directory, not
        # shimming something into it (you cannot shim absence) — same technique as langservers.
        $emptyDir = Join-Path ([IO.Path]::GetTempPath()) ('setup-biceptools-nopath-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $emptyDir -Force | Out-Null
        $pwshName = if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' }
        $pwshExe = Join-Path $PSHOME $pwshName
        $origPath = $env:PATH
        try
        {
            $env:PATH = $emptyDir
            $output = & $pwshExe -NoProfile -File $script:SetupScript -Module biceptools 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Match 'dotnet not found'
        }
        finally
        {
            $env:PATH = $origPath
            Remove-Item -Path $emptyDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    # Both tests above return before the install loop (one at the -DryRun branch, one at the
    # dotnet guard), so without this the loop itself — the `dotnet tool list --global` idempotency
    # check and the install exit-code check — is never executed by the suite. Driven against a fake
    # `dotnet` on a stripped PATH, the same shim technique the langservers suite uses for volta.
    Context 'install loop, driven against a shimmed dotnet' -Skip:(-not $IsWindows) {
        BeforeAll {
            $script:PwshExe = Join-Path $PSHOME 'pwsh.exe'

            # Writes a dotnet.cmd that echoes the args it was handed (so a test can assert WHICH
            # subcommand ran), reports $AlreadyInstalled via `tool list --global` output, and exits
            # `tool install --global` with $InstallExitCode. Must be declared `function script:`
            # inside BeforeAll — a bare `function` in a Context body is not in scope for its It
            # blocks under Pester 5.
            function script:New-DotnetShim ([bool]$AlreadyInstalled, [int]$InstallExitCode)
            {
                $dir = Join-Path ([IO.Path]::GetTempPath()) ('setup-biceptools-shim-' + [guid]::NewGuid())
                New-Item -ItemType Directory -Path $dir -Force | Out-Null
                $listOutput = if ($AlreadyInstalled)
                {
                    'echo Package Id                Version      Commands' + "`r`n" +
                    'echo azure.bicep.langserver     1.0.0        bicep-ls'
                }
                else
                {
                    'echo Package Id                Version      Commands'
                }
                Set-Content -Path (Join-Path $dir 'dotnet.cmd') -Encoding ASCII -Value @"
@echo off
echo SHIM-CALLED %*
if "%1"=="tool" if "%2"=="list" (
$listOutput
    exit /b 0
)
if "%1"=="tool" if "%2"=="install" (
    exit /b $InstallExitCode
)
exit /b 0
"@
                return $dir
            }
        }

        It 'skips the install when the package already shows in `dotnet tool list --global`' {
            $shimDir = New-DotnetShim -AlreadyInstalled $true -InstallExitCode 0
            $origPath = $env:PATH
            try
            {
                $env:PATH = $shimDir
                $output = & $script:PwshExe -NoProfile -File $script:SetupScript -Module biceptools 2>&1 | Out-String
                $LASTEXITCODE | Should -Be 0
                $output | Should -Match '\(already installed\)'
                $output | Should -Not -Match 'SHIM-CALLED tool install'
            }
            finally
            {
                $env:PATH = $origPath
                Remove-Item -Path $shimDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        It 'reports a failure rather than success when the install exits non-zero' {
            $shimDir = New-DotnetShim -AlreadyInstalled $false -InstallExitCode 1
            $origPath = $env:PATH
            try
            {
                $env:PATH = $shimDir
                $output = & $script:PwshExe -NoProfile -File $script:SetupScript -Module biceptools 2>&1 | Out-String
                $output | Should -Match 'SHIM-CALLED tool install --global Azure\.Bicep\.LangServer'
                $output | Should -Match 'dotnet tool install --global Azure\.Bicep\.LangServer failed \(exit 1\)'
                $output | Should -Not -Match 'installed Azure\.Bicep\.LangServer'
            }
            finally
            {
                $env:PATH = $origPath
                Remove-Item -Path $shimDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
}

Describe 'setup.ps1 -Module ai-agents (composite)' {
    It 'runs the Claude, Codex, and Pi modules in sequence without duplicating any of them' -Skip:(-not $IsWindows) {
        $tmpHome = Join-Path ([IO.Path]::GetTempPath()) ('setup-ai-agents-composite-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $tmpHome -Force | Out-Null
        $origUP = $env:USERPROFILE
        try
        {
            $env:USERPROFILE = $tmpHome
            $output = & pwsh -NoProfile -File $script:SetupScript -Module ai-agents -DryRun 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0
            $output | Should -Not -Match "Unknown module 'ai-agents'"
            @($output | Select-String -Pattern '=== Claude Code ===').Count | Should -Be 1
            @($output | Select-String -Pattern '=== Codex CLI ===').Count | Should -Be 1
            @($output | Select-String -Pattern '=== Pi ===').Count | Should -Be 1
            # Codex's MCP cleanup gates on ~/.claude/settings.json already existing (issue
            # #72), so Claude must project first — proves the composite doesn't just alias 'all'.
            $output.IndexOf('=== Claude Code ===') | Should -BeLessThan $output.IndexOf('=== Codex CLI ===')
            $output.IndexOf('=== Codex CLI ===') | Should -BeLessThan $output.IndexOf('=== Pi ===')
        }
        finally
        {
            $env:USERPROFILE = $origUP
            Remove-Item -Path $tmpHome -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Context 'Pi failure isolation (dot-sourced, functions mocked to fault-inject)' {
        BeforeAll {
            # Load real functions into this scope without running the main dispatch (the script
            # exits 1 for a truly empty -Module, so pass a harmless bogus module — same pattern
            # as the 'relative reparse-target comparison' Describe block below).
            . $script:SetupScript -Module bogus -DryRun *>$null
        }

        It 'does not abort Claude or Codex projection when Pi throws an unanticipated error' -Skip:(-not $IsWindows) {
            Mock Install-Pi { throw 'simulated unanticipated Pi failure' }
            $threw = $false
            try
            {
                $output = Install-AiAgents 6>&1 | Out-String
            }
            catch
            {
                $threw = $true
            }
            $threw | Should -BeFalse
            $output | Should -Match '=== Claude Code ==='
            $output | Should -Match '=== Codex CLI ==='
            $output | Should -Match 'simulated unanticipated Pi failure'
        }
    }
}

Describe 'setup.ps1 -Module all' {
    It 'runs the full module set in -DryRun without error (Windows-only)' -Skip:(-not $IsWindows) {
        # Non-Windows hits [Environment]::GetFolderPath('MyDocuments') returning an empty string
        # inside Install-PowerShell, which throws even under -DryRun (Join-Path with an empty
        # base path) — a genuine Windows-only API gap, not something -DryRun is meant to paper
        # over. Verified locally on Linux: `Join-Path: Cannot bind argument to parameter 'Path'
        # because it is an empty string.` So this smoke test only runs on windows-latest, which
        # is where the full module set is meant to work end to end.
        $output = & pwsh -NoProfile -File $script:SetupScript -Module all -DryRun 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0
        $output | Should -Not -Match 'Unknown module'
    }

    It 'runs Claude, Codex, and Pi exactly once via the ai-agents composite (no duplicate runs)' -Skip:(-not $IsWindows) {
        $output = & pwsh -NoProfile -File $script:SetupScript -Module all -DryRun 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0
        @($output | Select-String -Pattern '=== Claude Code ===').Count | Should -Be 1
        @($output | Select-String -Pattern '=== Codex CLI ===').Count | Should -Be 1
        @($output | Select-String -Pattern '=== Pi ===').Count | Should -Be 1
    }

    It 'runs langservers after winget (whose curated set carries Volta) and before herdr' -Skip:(-not $IsWindows) {
        # Two ordering constraints, both enforced here rather than left to a comment: langservers
        # depends on Volta, which is part of the winget module's curated package set, and herdr must
        # stay LAST (it writes hook registrations through a settings.json the claude module
        # symlinks into the repo).
        $output = & pwsh -NoProfile -File $script:SetupScript -Module all -DryRun 2>&1 | Out-String
        $winget = $output.IndexOf('=== winget packages')
        $langservers = $output.IndexOf('=== Language servers')
        $herdr = $output.IndexOf('=== Herdr')
        $winget      | Should -BeGreaterThan -1
        $langservers | Should -BeGreaterThan $winget
        $herdr       | Should -BeGreaterThan $langservers
    }

    It 'runs biceptools after winget (whose curated set carries the .NET SDK) and before herdr' -Skip:(-not $IsWindows) {
        # Same two ordering constraints as langservers, above, against the .NET SDK instead of Volta.
        $output = & pwsh -NoProfile -File $script:SetupScript -Module all -DryRun 2>&1 | Out-String
        $winget = $output.IndexOf('=== winget packages')
        $biceptools = $output.IndexOf('=== Bicep tools')
        $herdr = $output.IndexOf('=== Herdr')
        $winget     | Should -BeGreaterThan -1
        $biceptools | Should -BeGreaterThan $winget
        $herdr      | Should -BeGreaterThan $biceptools
    }

    It 'runs bicep after winget (whose curated set carries Microsoft.Bicep) and before herdr' -Skip:(-not $IsWindows) {
        $output = & pwsh -NoProfile -File $script:SetupScript -Module all -DryRun 2>&1 | Out-String
        $winget = $output.IndexOf('=== winget packages')
        $bicep = $output.IndexOf('=== Bicep CLI')
        $herdr = $output.IndexOf('=== Herdr')
        $winget | Should -BeGreaterThan -1
        $bicep  | Should -BeGreaterThan $winget
        $herdr  | Should -BeGreaterThan $bicep
    }

    It 'runs azurecli after bicep (both check the winget set) and before herdr' -Skip:(-not $IsWindows) {
        $output = & pwsh -NoProfile -File $script:SetupScript -Module all -DryRun 2>&1 | Out-String
        $bicep = $output.IndexOf('=== Bicep CLI')
        $azurecli = $output.IndexOf('=== Azure CLI (az)')
        $herdr = $output.IndexOf('=== Herdr')
        $bicep    | Should -BeGreaterThan -1
        $azurecli | Should -BeGreaterThan $bicep
        $herdr    | Should -BeGreaterThan $azurecli
    }

    It 'runs azuremcp after winget (whose curated set carries the .NET SDK) and before herdr' -Skip:(-not $IsWindows) {
        $output = & pwsh -NoProfile -File $script:SetupScript -Module all -DryRun 2>&1 | Out-String
        $winget = $output.IndexOf('=== winget packages')
        $azuremcp = $output.IndexOf('=== Azure MCP')
        $herdr = $output.IndexOf('=== Herdr')
        $winget   | Should -BeGreaterThan -1
        $azuremcp | Should -BeGreaterThan $winget
        $herdr    | Should -BeGreaterThan $azuremcp
    }
}

Describe 'relative reparse-target comparison' {
    BeforeAll {
        # Load helper functions without running a real module.
        . $script:SetupScript -Module bogus *>$null
    }

    It 'canonicalizes a relative target against the link parent' {
        $root = Join-Path ([IO.Path]::GetTempPath()) ('link-target-resolution-' + [guid]::NewGuid())
        $link = Join-Path $root 'nested/live-link'
        $expected = [IO.Path]::GetFullPath((Join-Path $root 'target'))
        Resolve-LinkTargetPath -Link $link -Target '../target' | Should -Be $expected
    }

    It 'fails closed when a target cannot be resolved' {
        Resolve-LinkTargetPath -Link ([IO.Path]::GetTempPath()) -Target ([string][char]0) | Should -BeNullOrEmpty
    }
}

Describe 'New-FileSymlink failure recovery' {
    # Probe real symlink privilege (Developer Mode / admin) here, directly in the Describe body,
    # so it runs during Pester's discovery phase — the same phase that evaluates each It's -Skip
    # parameter below. A probe set inside BeforeAll runs only in the later run phase, after -Skip
    # has already been evaluated against an unset variable, which would skip these tests
    # unconditionally regardless of host privilege.
    #
    # New-FileSymlink itself swallows the privilege error and rolls back, so a failed backup
    # count on an unprivileged host would otherwise look like a regression rather than a skip.
    # The probe runs on every OS, so the backup test below also runs on Linux.
    $script:CanCreateSymlink = $false
    $probeDir = Join-Path ([IO.Path]::GetTempPath()) ('setup-symlink-probe-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $probeDir -Force | Out-Null
    try
    {
        New-Item -ItemType SymbolicLink -Path (Join-Path $probeDir 'link') -Target $probeDir -ErrorAction Stop | Out-Null
        $script:CanCreateSymlink = $true
    }
    catch
    {
        $script:CanCreateSymlink = $false
    }
    finally
    {
        Remove-Item -Path $probeDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    BeforeAll {
        # -Module bogus keeps the top-level script from exiting early (`$Module.Count` is 1) and
        # does no real filesystem work (falls to the `default` unknown-module warn branch), so
        # it's safe to dot-source in-process to pull New-FileSymlink / Backup-Existing into this
        # Describe's scope without running any of the actual install modules.
        . $script:SetupScript -Module bogus *>$null
    }

    BeforeEach {
        $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('symlink-restore-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $script:Tmp -Force | Out-Null
        $script:Link = Join-Path $script:Tmp 'live.conf'
        $script:Target = Join-Path $script:Tmp 'target.conf'
        Set-Content -Path $script:Link -Value 'ORIGINAL CONTENT' -Encoding UTF8
        Set-Content -Path $script:Target -Value 'TARGET CONTENT' -Encoding UTF8
    }
    AfterEach {
        Remove-Item -Path $script:Tmp -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'restores the original file when New-Item -ItemType SymbolicLink fails' {
        # Regression: Backup-Existing renamed the live file away BEFORE the symlink attempt.
        # When New-Item then failed (e.g. no Developer Mode on Windows), the user's real config
        # was left renamed to a .bak file with nothing in its place.
        Mock New-Item {
            throw 'A required privilege is not held by the client (simulated: no Developer Mode)'
        } -ParameterFilter { $ItemType -eq 'SymbolicLink' }

        New-FileSymlink -Link $script:Link -Target $script:Target

        (Test-Path -LiteralPath $script:Link) | Should -Be $true
        (Get-Content -LiteralPath $script:Link -Raw).Trim() | Should -Be 'ORIGINAL CONTENT'
        # No stray .bak file should be left behind once restored.
        @(Get-ChildItem -Path $script:Tmp -Filter '*.bak.*') | Should -BeNullOrEmpty
    }

    It 'removes an existing link instead of renaming it to a backup' -Skip:(-not $IsWindows) {
        # A symlink or junction holds no content of its own, so a .bak copy of it backs nothing up.
        $targetDir = Join-Path $script:Tmp 'repo-dir'
        $targetFile = Join-Path $targetDir 'keep.txt'
        $liveLink = Join-Path $script:Tmp 'live-dir'
        New-Item -ItemType Directory -Path $targetDir | Out-Null
        Set-Content -Path $targetFile -Value 'repo'
        New-Item -ItemType Junction -Path $liveLink -Target $targetDir | Out-Null

        $result = Backup-Existing $liveLink

        $result | Should -BeNullOrEmpty
        Get-Item -LiteralPath $liveLink -Force -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        @(Get-ChildItem -Path $script:Tmp -Filter 'live-dir.bak.*' -Force) | Should -BeNullOrEmpty
        Get-Content -LiteralPath $targetFile | Should -Be 'repo'
    }

    It 'backs up a pre-existing plain file before migrating it to a symlink' -Skip:(-not $script:CanCreateSymlink) {
        # AC: existing agent/configuration files (e.g. ~/.claude/CLAUDE.md, AGENTS.md) are backed
        # up before the destructive migration to a symlink, not silently overwritten.
        New-FileSymlink -Link $script:Link -Target $script:Target

        $backups = @(Get-ChildItem -Path $script:Tmp -Filter 'live.conf.bak.*')
        $backups.Count | Should -Be 1
        (Get-Content -LiteralPath $backups[0].FullName -Raw).Trim() | Should -Be 'ORIGINAL CONTENT'
        (Get-Item -LiteralPath $script:Link).Attributes -band [IO.FileAttributes]::ReparsePoint | Should -Not -Be 0
    }
}
