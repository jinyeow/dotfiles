#Requires -Version 7
# End-to-end profile load. The unit tests for the profile lift functions out by AST, so a
# load-time failure (a Linux-only path bug, a bad dot-source) never reaches them. This test
# installs the profile into a throwaway home the way each installer does, loads it in a child
# `pwsh -NoProfile -NonInteractive`, then runs both deferred phases and checks that no error is
# recorded. HOME, USERPROFILE and the XDG dirs point at the temp dir, so the child reads and
# writes no real config, history or Az context.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:Repo = Convert-Path (Join-Path $PSScriptRoot '..')
    $script:TempHome = Join-Path ([System.IO.Path]::GetTempPath()) "profile-load-$([guid]::NewGuid().ToString('n'))"
    $configHome = Join-Path $script:TempHome '.config'
    $psDir = if ($IsWindows) { Join-Path $script:TempHome 'Documents' 'PowerShell' } else { Join-Path $configHome 'powershell' }
    New-Item -ItemType Directory -Path $psDir, (Join-Path $script:TempHome '.local' 'share'), (Join-Path $script:TempHome '.cache') -Force | Out-Null
    $profileSource = Join-Path $script:Repo 'powershell' 'Microsoft.PowerShell_profile.ps1'
    $profileDirSource = Join-Path $script:Repo 'powershell' 'Profile'
    $script:StubPath = Join-Path $psDir 'Microsoft.PowerShell_profile.ps1'

    if ($IsWindows)
    {
        # hearth.jsonc places the stub and the Profile folder this way on Windows.
        Copy-Item -LiteralPath (Join-Path $script:Repo 'powershell' 'profile-stub.ps1') -Destination $script:StubPath
        New-Item -ItemType Junction -Path (Join-Path $psDir 'Profile') -Target $profileDirSource | Out-Null
    }
    else
    {
        # The same links as setup.sh install_powershell.
        New-Item -ItemType SymbolicLink -Path $script:StubPath -Target $profileSource | Out-Null
        New-Item -ItemType SymbolicLink -Path (Join-Path $psDir 'Profile') -Target $profileDirSource | Out-Null
    }

    # The child sets $PROFILE explicitly: on Windows it comes from the Documents known folder,
    # which USERPROFILE does not redirect.
    $script:ChildScript = Join-Path $script:TempHome 'load-profile.ps1'
    Set-Content -LiteralPath $script:ChildScript -Value @'
param([string] $ProfileStub)
$PROFILE = $ProfileStub
$Error.Clear()
. $PROFILE
$afterLoad = @($Error | ForEach-Object { "$_" })
$Error.Clear()
Initialize-DeferredProfile
Initialize-DeferredProfileSecondary
$afterDeferred = @($Error | ForEach-Object { "$_" })
[pscustomobject]@{
    LoadErrors     = $afterLoad
    DeferredErrors = $afterDeferred
    Dotfiles       = $env:DOTFILES
    RipgrepConfig  = $env:RIPGREP_CONFIG_PATH
    FzfOptsFile    = $env:FZF_DEFAULT_OPTS_FILE
    Editor         = $env:EDITOR
    Visual         = $env:VISUAL
} | ConvertTo-Json -Compress
'@

    # The isolated home goes into the child's environment block only; this session's HOME and
    # USERPROFILE stay as they are ($HOME itself is a read-only automatic variable).
    function Invoke-ProfileChild
    {
        param([string] $PathOverride, [string] $ModulePathPrefix)
        $psi = [System.Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
        foreach ($arg in '-NoProfile', '-NonInteractive', '-File', $script:ChildScript, '-ProfileStub', $script:StubPath)
        {
            $psi.ArgumentList.Add($arg)
        }
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardInput = $true
        $psi.Environment['HOME'] = $script:TempHome
        $psi.Environment['USERPROFILE'] = $script:TempHome
        $psi.Environment['XDG_CONFIG_HOME'] = $configHome
        $psi.Environment['XDG_DATA_HOME'] = Join-Path $script:TempHome '.local' 'share'
        $psi.Environment['XDG_CACHE_HOME'] = Join-Path $script:TempHome '.cache'
        $psi.Environment['AZURE_CONFIG_DIR'] = Join-Path $script:TempHome '.azure'
        if ($IsWindows)
        {
            # The Windows stub dot-sources the profile through DOTFILES. setup.sh sets no
            # DOTFILES, so on Linux the profile must find the repo through its own symlink.
            $psi.Environment['DOTFILES'] = $script:Repo
        }
        else
        {
            $psi.Environment.Remove('DOTFILES') | Out-Null
        }
        # A value the user already set must survive the load: the profile only fills in defaults.
        $psi.Environment['EDITOR'] = 'preset-editor'
        $psi.Environment['VISUAL'] = 'preset-visual'
        if ($PathOverride) { $psi.Environment['PATH'] = $PathOverride }
        if ($ModulePathPrefix)
        {
            $psi.Environment['PSModulePath'] = $ModulePathPrefix + [IO.Path]::PathSeparator + $env:PSModulePath
        }
        $proc = [System.Diagnostics.Process]::Start($psi)
        $proc.StandardInput.Close()
        $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
        $stderrTask = $proc.StandardError.ReadToEndAsync()
        # Bounded, so a hang in a deferred phase fails the test instead of stalling the run.
        if (-not $proc.WaitForExit(120000)) { $proc.Kill($true) }
        $proc.WaitForExit()
        $stdout = $stdoutTask.GetAwaiter().GetResult()
        $jsonLine = @($stdout -split '\r?\n' | Where-Object { $_.StartsWith('{') }) | Select-Object -Last 1
        [pscustomobject]@{
            Result = if ($jsonLine) { "$jsonLine" | ConvertFrom-Json } else { $null }
            RawOutput = $stdout + $stderrTask.GetAwaiter().GetResult()
        }
    }

    $full = Invoke-ProfileChild
    $script:Result = $full.Result
    $script:RawOutput = $full.RawOutput

    # PSFzf and Microsoft.WinGet.CommandNotFound throw on import when their binary is not on
    # PATH. A PATH with only pwsh's own folder keeps both modules installed and hides both
    # binaries.
    $script:Bare = Invoke-ProfileChild -PathOverride (Split-Path (Get-Process -Id $PID).Path)

    # A PSModulePath folder the user cannot read, as on a CI runner whose PSModulePath names
    # another account's home. chmod has no Windows equivalent here, so this case runs on Linux.
    if (-not $IsWindows)
    {
        $script:LockedDir = Join-Path $script:TempHome 'locked'
        New-Item -ItemType Directory -Path (Join-Path $script:LockedDir 'Modules') -Force | Out-Null
        chmod 000 $script:LockedDir
        $script:Locked = Invoke-ProfileChild -ModulePathPrefix (Join-Path $script:LockedDir 'Modules')
    }
}

AfterAll {
    if ($script:TempHome -and (Test-Path -LiteralPath $script:TempHome))
    {
        if ($script:LockedDir) { chmod 755 $script:LockedDir }
        Remove-Item -LiteralPath $script:TempHome -Recurse -Force -ErrorAction Ignore
    }
}

Describe 'Profile end-to-end load in an isolated home' {
    It 'completes the child session' {
        $script:Result | Should -Not -BeNullOrEmpty -Because $script:RawOutput
    }

    It 'records no errors while loading' {
        $script:Result.LoadErrors | Should -BeNullOrEmpty
    }

    It 'sets DOTFILES to the repo root' {
        $script:Result.Dotfiles | Should -BeExactly $script:Repo
    }

    It 'points RIPGREP_CONFIG_PATH at an existing file' {
        Test-Path -LiteralPath $script:Result.RipgrepConfig -PathType Leaf | Should -BeTrue -Because $script:Result.RipgrepConfig
    }

    It 'points FZF_DEFAULT_OPTS_FILE at an existing file' {
        Test-Path -LiteralPath $script:Result.FzfOptsFile -PathType Leaf | Should -BeTrue -Because $script:Result.FzfOptsFile
    }

    It 'keeps EDITOR and VISUAL values that were already set' {
        $script:Result.Editor | Should -BeExactly 'preset-editor'
        $script:Result.Visual | Should -BeExactly 'preset-visual'
    }

    It 'records no errors in the deferred phases' {
        $script:Result.DeferredErrors | Should -BeNullOrEmpty
    }
}

Describe 'Profile load with fzf and winget missing from PATH' {
    It 'completes the child session' {
        $script:Bare.Result | Should -Not -BeNullOrEmpty -Because $script:Bare.RawOutput
    }

    It 'records no errors while loading' {
        $script:Bare.Result.LoadErrors | Should -BeNullOrEmpty
    }

    It 'records no errors in the deferred phases' {
        $script:Bare.Result.DeferredErrors | Should -BeNullOrEmpty
    }
}

Describe 'Profile load with an unreadable PSModulePath folder' -Skip:$IsWindows {
    It 'records no errors while loading' {
        $script:Locked.Result.LoadErrors | Should -BeNullOrEmpty -Because $script:Locked.RawOutput
    }
}
