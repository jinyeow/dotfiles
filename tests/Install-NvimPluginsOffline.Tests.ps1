#Requires -Version 7
# Covers the parts of the offline Neovim installer that need no network: plugin staging from a
# local archive folder, the prerequisite checks, the language-server step against shimmed
# installers, the tool report, and language-servers.json against its other readers.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:Repo = Split-Path $PSScriptRoot -Parent
    $script:Offline = Join-Path $script:Repo 'nvim/offline'
    $script:DataFile = Join-Path $script:Repo 'nvim/language-servers.json'
    $script:Temp = Join-Path ([IO.Path]::GetTempPath()) ('nvim-offline-tests-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $script:Temp -Force | Out-Null

    # Runs a step in-process and splits what it printed from the failures it returned.
    function script:Invoke-Step
    {
        param([string]$Script, [hashtable]$Arguments = @{})
        $records = @(& (Join-Path $script:Offline $Script) @Arguments 6>&1)
        return [pscustomobject]@{
            Output = ($records | Where-Object { $_ -is [Management.Automation.InformationRecord] }) -join "`n"
            Failures = @($records | Where-Object { $_ -is [string] })
        }
    }

    # A command on its own PATH folder that appends its arguments to calls.log there and exits
    # with $ExitCode. $ListOutput, when given, is what `<name> tool list ...` prints instead.
    # The step sends installer output to the host, which Invoke-Step cannot capture.
    function script:New-Shim
    {
        param([string]$Name, [int]$ExitCode = 0, [string]$ListOutput)
        $dir = Join-Path $script:Temp ('shim-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        if ($IsWindows)
        {
            $list = if ($ListOutput) { "if `"%1`"==`"tool`" if `"%2`"==`"list`" ( echo $ListOutput& exit /b 0 )`r`n" } else { '' }
            Set-Content -Path (Join-Path $dir "$Name.cmd") -Encoding ASCII -Value "@echo off`r`n${list}echo SHIM-CALLED %*>>`"%~dp0calls.log`"`r`nexit /b $ExitCode"
        }
        else
        {
            $list = if ($ListOutput) { "if [ `"`$1 `$2`" = 'tool list' ]; then echo '$ListOutput'; exit 0; fi`n" } else { '' }
            $path = Join-Path $dir $Name
            Set-Content -Path $path -Value "#!/bin/sh`n${list}echo `"SHIM-CALLED `$*`" >> `"`${0%/*}/calls.log`"`nexit $ExitCode"
            chmod +x $path
        }
        return $dir
    }

    function script:Get-ShimCalls ([string]$Dir)
    {
        $log = Join-Path $Dir 'calls.log'
        if (Test-Path $log) { return Get-Content $log -Raw }
        return ''
    }

    function script:New-CodeloadZip
    {
        param([string]$Root, [string]$Owner, [string]$Repo, [string]$Rev)
        $src = Join-Path $script:Temp ('src-' + [guid]::NewGuid().ToString('N'))
        $top = Join-Path $src "$Repo-$Rev/plugin"
        New-Item -ItemType Directory -Path $top -Force | Out-Null
        Set-Content -Path (Join-Path $top "$Repo.lua") -Value "-- $Rev"
        $zipDir = Join-Path $Root "$Owner/$Repo/zip"
        New-Item -ItemType Directory -Path $zipDir -Force | Out-Null
        Compress-Archive -Path (Join-Path $src "$Repo-$Rev") -DestinationPath (Join-Path $zipDir "$Rev.zip")
        Move-Item (Join-Path $zipDir "$Rev.zip") (Join-Path $zipDir $Rev)
    }
}

AfterAll {
    Remove-Item -Path $script:Temp -Recurse -Force -ErrorAction SilentlyContinue
}

Describe 'Install-NvimPluginsOffline.ps1' {
    It 'replaces Install-PluginsOffline.ps1, and the README names the new script' {
        Test-Path (Join-Path $script:Repo 'nvim/Install-PluginsOffline.ps1') | Should -BeFalse
        Test-Path (Join-Path $script:Repo 'nvim/Install-NvimPluginsOffline.ps1') | Should -BeTrue
        $readme = Get-Content (Join-Path $script:Repo 'nvim/README.md') -Raw
        $readme | Should -Not -Match 'Install-PluginsOffline'
        $readme | Should -Match 'Install-NvimPluginsOffline\.ps1'
    }
}

Describe 'Install-NvimPlugins.ps1' {
    BeforeAll {
        $script:Archives = Join-Path $script:Temp 'archives'
        New-CodeloadZip -Root $script:Archives -Owner 'owner' -Repo 'alpha' -Rev 'aaa1111'
        New-CodeloadZip -Root $script:Archives -Owner 'owner' -Repo 'alpha' -Rev 'aaa2222'
        New-CodeloadZip -Root $script:Archives -Owner 'owner' -Repo 'beta' -Rev 'bbb1111'
        $script:OptDir = Join-Path $script:Temp 'opt'
        $script:Lockfile = Join-Path $script:Temp 'lock.json'

        function script:Set-Lock ([string]$AlphaRev)
        {
            $lock = @{ plugins = [ordered]@{
                    alpha = @{ src = 'https://github.com/owner/alpha'; rev = $AlphaRev }
                    beta = @{ src = 'https://github.com/owner/beta.git'; rev = 'bbb1111' }
                    gamma = @{ src = 'https://gitlab.com/owner/gamma'; rev = 'ccc1111' }
                }
            }
            Set-Content -Path $script:Lockfile -Value ($lock | ConvertTo-Json -Depth 5)
        }
        $script:StepArgs = @{ OptDir = $script:OptDir; Lockfile = $script:Lockfile; ArchiveRoot = $script:Archives }
    }

    It 'places each plugin at its pinned revision and reports a non-github source' {
        Set-Lock -AlphaRev 'aaa1111'
        $result = Invoke-Step 'Install-NvimPlugins.ps1' $script:StepArgs
        Get-Content (Join-Path $script:OptDir 'alpha/plugin/alpha.lua') | Should -Be '-- aaa1111'
        Get-Content (Join-Path $script:OptDir 'beta/.codeload-rev') -Raw | Should -Be 'bbb1111'
        $result.Failures.Count | Should -Be 1
        $result.Failures[0] | Should -Match '^gamma: .*not a github\.com URL'
    }

    It 'leaves current plugins alone on a second run' {
        $marker = Get-Item -Force (Join-Path $script:OptDir 'alpha/.codeload-rev')
        $result = Invoke-Step 'Install-NvimPlugins.ps1' $script:StepArgs
        $result.Output | Should -Match '0 installed, 2 current'
        (Get-Item -Force $marker.FullName).LastWriteTimeUtc | Should -Be $marker.LastWriteTimeUtc
    }

    It 'replaces a plugin whose pinned revision changed' {
        Set-Lock -AlphaRev 'aaa2222'
        $result = Invoke-Step 'Install-NvimPlugins.ps1' $script:StepArgs
        $result.Output | Should -Match '1 installed, 1 current'
        Get-Content (Join-Path $script:OptDir 'alpha/plugin/alpha.lua') | Should -Be '-- aaa2222'
    }
}

Describe 'Install-NvimParsers.ps1' {
    It 'reads the 16 parsers from treesitter.lua, without org' {
        . (Join-Path $script:Offline 'Common.ps1')
        $parsers = Get-ParserList -Path (Join-Path $script:Repo 'nvim/lua/config/treesitter.lua')
        $parsers.Count | Should -Be 16
        $parsers | Should -Contain 'markdown_inline'
        $parsers | Should -Contain 'c_sharp'
        $parsers | Should -Not -Contain 'org'
    }

    It 'asks for the plugins step when nvim-treesitter is missing' {
        $result = Invoke-Step 'Install-NvimParsers.ps1' @{ OptDir = (Join-Path $script:Temp 'empty-opt') }
        $result.Failures | Should -HaveCount 1
        $result.Failures[0] | Should -Match 'run the plugins step first'
    }

    It 'names the tree-sitter CLI when it is not on PATH' {
        $opt = Join-Path $script:Temp 'ts-opt'
        $parsersLua = Join-Path $opt 'nvim-treesitter/lua/nvim-treesitter/parsers.lua'
        New-Item -ItemType Directory -Path (Split-Path $parsersLua) -Force | Out-Null
        Set-Content -Path $parsersLua -Value 'return {}'
        $origPath = $env:PATH
        try
        {
            $env:PATH = Join-Path $script:Temp 'no-such-dir'
            $result = Invoke-Step 'Install-NvimParsers.ps1' @{ OptDir = $opt }
        }
        finally
        {
            $env:PATH = $origPath
        }
        $result.Failures | Should -HaveCount 1
        $result.Failures[0] | Should -Match 'tree-sitter CLI is not on PATH'
    }
}

Describe 'Install-NvimServers.ps1' {
    BeforeAll {
        $script:Fixture = Join-Path $script:Temp 'servers.json'
        $servers = @(
            @{ name = 'fakels'; installer = 'volta'; package = 'fake-ls'; binary = 'fake-ls-bin'; host = 'npm.example.invalid' }
            @{ name = 'faketool'; installer = 'dotnet-tool'; package = 'Fake.Tool'; prerelease = $true; binary = 'fake-tool'; host = 'nuget.example.invalid' }
            @{ name = 'handmade'; installer = 'manual'; binary = 'handmade-ls'; host = 'releases.example.invalid'; how = 'unzip it onto PATH' }
        )
        Set-Content -Path $script:Fixture -Value (@{ servers = $servers } | ConvertTo-Json -Depth 5)

        function script:Invoke-Servers
        {
            param([string]$Path, [string[]]$AssumeReachable = @())
            $origPath = $env:PATH
            try
            {
                $env:PATH = $Path
                return Invoke-Step 'Install-NvimServers.ps1' @{ DataFile = $script:Fixture; AssumeReachable = $AssumeReachable }
            }
            finally
            {
                $env:PATH = $origPath
            }
        }
    }

    It 'skips a server whose installer is not on PATH' {
        $result = Invoke-Servers -Path (Join-Path $script:Temp 'no-such-dir')
        $result.Output | Should -Match 'fakels: skipped, volta is not on PATH'
        $result.Output | Should -Match 'faketool: skipped, dotnet is not on PATH'
        $result.Failures | Should -HaveCount 0
    }

    It 'skips a server whose host does not answer, naming the host' {
        $shim = New-Shim 'volta'
        $result = Invoke-Servers -Path $shim
        $result.Output | Should -Match 'fakels: skipped, npm\.example\.invalid is not reachable'
        Get-ShimCalls $shim | Should -BeNullOrEmpty
        $result.Failures | Should -HaveCount 0
    }

    It 'installs through volta when the host answers' {
        $shim = New-Shim 'volta'
        $result = Invoke-Servers -Path $shim -AssumeReachable 'npm.example.invalid'
        Get-ShimCalls $shim | Should -Match 'SHIM-CALLED install fake-ls'
        $result.Output | Should -Match 'fakels: installed fake-ls'
        $result.Failures | Should -HaveCount 0
    }

    It 'returns a failure that names the server when the install fails' {
        $result = Invoke-Servers -Path (New-Shim 'volta' -ExitCode 1) -AssumeReachable 'npm.example.invalid'
        $result.Failures | Should -HaveCount 1
        $result.Failures[0] | Should -Match '^fakels: volta install of fake-ls failed \(exit 1\)'
    }

    It 'leaves a volta server alone when its binary is on PATH' {
        $dir = New-Shim 'volta'
        $binary = New-Shim 'fake-ls-bin'
        $result = Invoke-Servers -Path ($dir + [IO.Path]::PathSeparator + $binary) -AssumeReachable 'npm.example.invalid'
        $result.Output | Should -Match 'fakels: current'
        Get-ShimCalls $dir | Should -BeNullOrEmpty
    }

    It 'installs a .NET tool with --prerelease when the entry asks for it' {
        $shim = New-Shim 'dotnet' -ListOutput 'other.tool 1.0 other'
        $result = Invoke-Servers -Path $shim -AssumeReachable 'nuget.example.invalid'
        Get-ShimCalls $shim | Should -Match 'SHIM-CALLED tool install --global Fake\.Tool --prerelease'
        $result.Failures | Should -HaveCount 0
    }

    It 'leaves a .NET tool alone when dotnet already lists it' {
        $shim = New-Shim 'dotnet' -ListOutput 'fake.tool 1.0 fake-tool'
        $result = Invoke-Servers -Path $shim -AssumeReachable 'nuget.example.invalid'
        $result.Output | Should -Match 'faketool: current'
        Get-ShimCalls $shim | Should -BeNullOrEmpty
    }

    It 'says how to get a manual server, and its host' {
        $result = Invoke-Servers -Path (Join-Path $script:Temp 'no-such-dir')
        $result.Output | Should -Match 'handmade: not on PATH; from releases\.example\.invalid, unzip it onto PATH'
    }
}

Describe 'Test-NvimTools.ps1' {
    It 'reports every tool as missing with how to get it, and returns no failures' {
        $origPath = $env:PATH
        try
        {
            $env:PATH = Join-Path $script:Temp 'no-such-dir'
            $result = Invoke-Step 'Test-NvimTools.ps1'
        }
        finally
        {
            $env:PATH = $origPath
        }
        foreach ($tool in 'tree-sitter', 'zig', 'rg', 'fzf', 'shellcheck')
        {
            $result.Output | Should -Match "(?m)^    $([regex]::Escape($tool)): missing, .*winget install "
        }
        $result.Failures | Should -HaveCount 0
    }
}

Describe 'language-servers.json' {
    BeforeAll {
        $script:Servers = (Get-Content $script:DataFile -Raw | ConvertFrom-Json).servers
        $script:Volta = @($script:Servers | Where-Object installer -EQ 'volta')
    }

    It 'gives every server an installer, a host, and what that installer needs' {
        foreach ($server in $script:Servers)
        {
            $server.installer | Should -BeIn @('volta', 'dotnet-tool', 'manual') -Because $server.name
            $server.host | Should -Not -BeNullOrEmpty -Because $server.name
            if ($server.installer -eq 'manual') { $server.how | Should -Not -BeNullOrEmpty -Because $server.name }
            else { $server.package | Should -Not -BeNullOrEmpty -Because $server.name }
        }
    }

    It 'names only servers that lsp.lua configures' {
        $lsp = Get-Content (Join-Path $script:Repo 'nvim/lua/config/lsp.lua') -Raw
        foreach ($server in $script:Servers)
        {
            $lsp | Should -Match "'$([regex]::Escape($server.name))'"
        }
    }

    It 'lists the same Volta servers as setup.sh' {
        $setupSh = Get-Content (Join-Path $script:Repo 'setup.sh') -Raw
        $block = [regex]::Match($setupSh, '(?s)install_langservers\(\) \{.*?local servers=\((.*?)\)')
        $block.Success | Should -BeTrue
        $fromSh = @($block.Groups[1].Value -split '\s+' | Where-Object { $_ })
        $fromJson = @($script:Volta | ForEach-Object { "$($_.package):$($_.binary)" })
        $fromSh | Should -Be $fromJson
    }

    It 'feeds setup.ps1''s langservers and biceptools modules' {
        $setup = Join-Path $script:Repo 'setup.ps1'
        $output = & pwsh -NoProfile -File $setup -Module langservers -DryRun 2>&1 | Out-String
        foreach ($server in $script:Volta)
        {
            $output | Should -Match "volta install $([regex]::Escape($server.package))"
        }
        $bicep = ($script:Servers | Where-Object name -EQ 'bicep').package
        $output = & pwsh -NoProfile -File $setup -Module biceptools -DryRun 2>&1 | Out-String
        $output | Should -Match "dotnet tool install --global $([regex]::Escape($bicep))"
    }
}
