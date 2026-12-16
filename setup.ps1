#Requires -Version 7
<#
.SYNOPSIS
    Install dotfiles on Windows.

.DESCRIPTION
    Installs tools and sets machine state, and runs hearth
    (https://github.com/jinyeow/hearth) to place each module's files from hearth.jsonc.
    Safe to re-run: hearth apply --backup keeps a copy of each target it replaces.

.PARAMETER Module
    One or more modules to install: neovim, vim, powershell, git, bash, tig, tmux, zellij, psmux, herdr, yazi, curl, claude, codex, pi, ai-agents, context7, fastmail, langservers, biceptools, bicep, azurecli, azuremcp, lazygit, windowsterminal, bat, vscode, winget, all.
    'ai-agents' is a composite that runs claude, codex, and pi in sequence; 'all' uses it
    instead of listing the three individually. claude, codex, and pi remain independently
    invocable on their own.
    Optional when -CleanBackups is specified.

.PARAMETER DryRun
    Preview what would happen without making any changes. Runs hearth plan instead of hearth apply.

.PARAMETER CleanBackups
    Remove old backup files (.bak.TIMESTAMP) left by previous runs. A backup that is a
    symlink or junction holds no content, so it is always removed, even with -KeepBackups 0
    and -MaxBackupAgeDays 0. Older runs of setup made these backups; hearth keeps its own backups
    under its State folder.

.PARAMETER KeepBackups
    When -CleanBackups is set: keep this many of the most recent backups per file. Default: 5. 0 = no limit.

.PARAMETER MaxBackupAgeDays
    When -CleanBackups is set: delete backups older than this many days. Default: 0 (disabled).

.EXAMPLE
    .\setup.ps1 -Module neovim,powershell
    .\setup.ps1 -Module git
    .\setup.ps1 -Module all -DryRun
    .\setup.ps1 -CleanBackups
    .\setup.ps1 -CleanBackups -KeepBackups 3
    .\setup.ps1 -Module git -CleanBackups -MaxBackupAgeDays 30
#>
param(
    [string[]] $Module = @(),

    [switch] $DryRun,


    [switch] $CleanBackups,
    [int] $KeepBackups = 5,
    [int] $MaxBackupAgeDays = 0
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Dotfiles = $PSScriptRoot

# The Bicep MCP server version that Claude Code (biceptools) and Codex (codex/config.toml) run. Keep
# it in step with the Bicep CLI and bicep-ls; a test compares it with codex/config.toml.
$BicepMcpPackage = 'Azure.Bicep.McpServer@0.49.2'

# This script targets Windows (see root AGENTS.md); $env:USERPROFILE is normally set by the
# OS. But its -DryRun path is also exercised by cross-platform Pester tests in CI, and pwsh on
# non-Windows never populates $env:USERPROFILE, so every Join-Path against it below would throw
# on a null path. $HOME is PowerShell's own cross-platform automatic variable — fall back to it.
if (-not $env:USERPROFILE) { $env:USERPROFILE = $HOME }

# Expand 'all'
if ($Module -contains 'all')
{
    # 'herdr' MUST come after 'claude' and 'codex': it runs `herdr integration install <agent>`,
    # which writes a hook registration into each agent's settings. claude's registration lands in
    # ~/.claude/settings.json, a file hearth places for the claude module. If herdr ran first on a
    # new machine, hearth would find a settings.json it does not manage and skip it, so the
    # claude module's own settings would never be placed.
    #
    # 'langservers' comes after 'winget': it installs npm packages through Volta, which is part of
    # the curated winget set (Volta.Volta in winget/packages.json), so the order encodes the
    # dependency direction. Note the winget module only PRINTS the bootstrap command — it installs
    # nothing — so on a bare machine Volta is absent until winget/packages.ps1 has actually been
    # run; until then langservers warns and skips, and a re-run afterwards picks it up.
    #
    # 'biceptools' carries the same two-run caveat as 'langservers', against the .NET SDK instead
    # of Volta (both are part of the curated winget set): it must come after 'winget' and before
    # 'herdr' (below), which must stay last. 'azuremcp' installs a .NET global tool too, so the
    # same placement applies to it, and 'bicep' and 'azurecli' check for Microsoft.Bicep and
    # Microsoft.AzureCLI from the same winget set.
    #
    # 'ai-agents' replaces individually listing 'claude', 'codex', 'pi': it is the composite
    # module that runs all three in sequence (see Install-AiAgents). Listing both here would run
    # each runtime twice, since $Module is only deduplicated by name, not by the runtimes a
    # composite entry fans out to.
    $Module = @('neovim', 'vim', 'powershell', 'git', 'bash', 'tig', 'tmux', 'zellij', 'psmux', 'yazi', 'curl', 'ai-agents', 'context7', 'fastmail', 'lazygit', 'windowsterminal', 'bat', 'vscode', 'winget', 'langservers', 'biceptools', 'bicep', 'azurecli', 'azuremcp', 'herdr')
}
# @() wrapper: `Select-Object -Unique` over an empty array yields $null (and a
# single value yields a scalar), so without it the `$Module.Count` guard below
# throws under StrictMode when no -Module is passed.
$Module = @($Module | Select-Object -Unique)

# ── Output helpers ────────────────────────────────────────────────────────────

function Write-Info    ($Msg) { Write-Host "[INFO]  $Msg" -ForegroundColor Cyan }
function Write-Ok      ($Msg) { Write-Host "[OK]    $Msg" -ForegroundColor Green }
function Write-Warn    ($Msg) { Write-Host "[WARN]  $Msg" -ForegroundColor Yellow }
function Write-Fail    ($Msg) { Write-Host "[ERROR] $Msg" -ForegroundColor Red }

# ── Core helpers ──────────────────────────────────────────────────────────────

# Removes a symlink or junction without touching its target.
function Remove-Link ([IO.FileSystemInfo]$Item)
{
    # OneDrive can set ReadOnly on a junction, and Remove-Item -Force cannot remove it then.
    $Item.Attributes = $Item.Attributes -band -bnot [IO.FileAttributes]::ReadOnly
    Remove-Item -LiteralPath $Item.FullName -Force
}

# Returns the backup path it moved $Path to. Returns $null when there was nothing to back up,
# the path was a link (removed, no content to restore), or -DryRun (nothing was actually moved).
function Backup-Existing ([string]$Path)
{
    # Test-Path resolves reparse points, so a symlink/junction whose target no longer exists
    # (e.g. after the dotfiles repo is moved to another drive) reads as "not present" — yet the
    # link entry still occupies the name and makes a later New-Item throw "already exists". Probe
    # with Get-Item -Force, which returns the reparse point WITHOUT following it, so re-running
    # setup.ps1 clears a stale/dangling link and self-heals a moved repo.
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if (-not $item) { return $null }
    # A symlink or junction, dangling or not, holds no content of its own, so remove it instead
    # of renaming it to a .bak. Test LinkType: OneDrive marks real files as reparse points too.
    if ($item.LinkType -in 'SymbolicLink', 'Junction')
    {
        if (-not $DryRun) { Remove-Link $item }
        Write-Warn "Removed old link:  $Path -> $(@($item.Target)[0])"
        return $null
    }
    $ts = Get-Date -Format 'yyyyMMdd_HHmmss'
    $backup = "${Path}.bak.${ts}"
    if (-not $DryRun)
    {
        Move-Item -LiteralPath $Path -Destination $backup
    }
    Write-Warn "Backed up:  $Path"
    Write-Warn "        ->  $backup"
    if ($DryRun) { return $null }
    return $backup
}

# Places a module's files from hearth.jsonc with hearth (https://github.com/jinyeow/hearth).
# -DryRun runs `hearth plan`, which exits 2 when it lists changes.
function Invoke-HearthApply ([string]$HearthModule)
{
    if (-not (Get-Command -Name hearth -ErrorAction Ignore))
    {
        Write-Fail "hearth not found on PATH, so the $HearthModule files were not placed."
        Write-Fail '        Install it: https://github.com/jinyeow/hearth#install'
        return
    }
    $verb = $DryRun ? 'plan' : 'apply'
    $hearthArgs = @($verb, $HearthModule, '--repo', $Dotfiles)
    if (-not $DryRun) { $hearthArgs += '--backup' }
    & hearth @hearthArgs | Out-Host
    $exitCode = $LASTEXITCODE
    if ($exitCode -eq 0 -or ($DryRun -and $exitCode -eq 2)) { return }
    if ($exitCode -eq 3)
    {
        Write-Warn "hearth skipped $HearthModule targets it does not manage yet, or found a Conflict."
        Write-Warn "        Review: hearth plan $HearthModule"
        Write-Warn '        Copy any change you want to keep from those files into the repo, then'
        Write-Warn "        replace them: hearth apply $HearthModule --force --backup"
        Write-Warn "        Moving a machine from links to hearth: $(Join-Path $Dotfiles 'docs\hearth-migration.md')"
        return
    }
    Write-Fail "hearth $verb $HearthModule failed (exit $exitCode)."
}

# ── Modules ───────────────────────────────────────────────────────────────────

function Install-Git
{
    Write-Host ''
    Write-Info '=== Git ==='
    Invoke-HearthApply git
    Test-GitHookSupport
}

# Config-based hooks (the [hook "dotfiles-<event>"] stanzas in gitconfig) need
# Git >= 2.54. Older git ignores them
# SILENTLY — no error, the hooks simply never run — so warn at install time.
function Test-GitHookSupport
{
    if (-not (Get-Command git -ErrorAction SilentlyContinue))
    {
        Write-Warn 'git not on PATH — cannot verify config-based hook support (needs >= 2.54).'
        return
    }

    [string] $raw = (& git --version) -replace '^git version\s*', ''
    if ($raw -notmatch '^(\d+)\.(\d+)')
    {
        Write-Warn "Could not parse git version '$raw' — config-based hooks need >= 2.54."
        return
    }

    [version] $found = [version]::new([int]$Matches[1], [int]$Matches[2])
    if ($found -lt [version]'2.54')
    {
        Write-Warn "git $raw is older than 2.54 — the global hooks (gitleaks, AI-reference scan) do not run."
        Write-Warn '  Upgrade git: below 2.54 git ignores the config-based hooks without an error.'
    }
    else
    {
        Write-Ok "git $raw supports config-based hooks (>= 2.54)."
    }
}

function Install-Neovim
{
    Write-Host ''
    Write-Info '=== Neovim ==='
    Invoke-HearthApply neovim
}

function Install-Vim
{
    Write-Host ''
    Write-Info '=== Vim ==='
    Invoke-HearthApply vim
}

function Install-PowerShell
{
    Write-Host ''
    Write-Info '=== PowerShell ==='


    $docs = [Environment]::GetFolderPath('MyDocuments')

    # Persist the dotfiles root as a user-scoped env var so the profile stub can
    # resolve it at load time rather than baking an absolute path into the file.
    # Re-running setup.ps1 is all that's needed if the repo moves.
    if ($DryRun)
    {
        Write-Info "[DRY RUN] would set DOTFILES=$Dotfiles (User env var)"
    }
    else
    {
        [Environment]::SetEnvironmentVariable('DOTFILES', $Dotfiles, 'User')
        Write-Ok "Env var:    DOTFILES = $Dotfiles  (User scope)"
    }

    # hearth copies powershell/profile-stub.ps1 into the pwsh 7 and VSCode profile locations,
    # both under Documents\PowerShell\, and powershell/Profile beside them. The shared profile is
    # pwsh-7.2-only (#Requires -Version 7.2), so Windows PowerShell 5.1 is intentionally NOT targeted:
    # see the orphaned-stub warning below and powershell/README.md.
    Invoke-HearthApply powershell

    # Warn about orphaned Windows PowerShell 5.1 stubs left by older installer runs. A PS5 stub
    # dot-sourcing the pwsh-7.2-only shared profile fails on load (#Requires -Version 7.2). We do NOT
    # auto-delete — the WindowsPowerShell\ dir holds real user content — only flag stubs older
    # runs generated (identified by their auto-generated header), with a manual removal command.
    if (-not $DryRun)
    {
        $ps5Stubs = @(
            (Join-Path $docs 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1'),
            (Join-Path $docs 'WindowsPowerShell\Microsoft.VSCode_profile.ps1')
        )
        foreach ($stub in $ps5Stubs)
        {
            if ((Test-Path $stub -PathType Leaf) -and
                ((Get-Content $stub -Raw -ErrorAction SilentlyContinue) -match 'Auto-generated by setup\.ps1'))
            {
                Write-Warn "Orphaned PS5 stub (shared profile needs pwsh 7): $stub"
                Write-Warn "        remove with:  Remove-Item '$stub'"
            }
        }
    }

}

function Install-Bash
{
    Write-Host ''
    Write-Info '=== Bash ==='
    Write-Warn 'Bash module is Linux/WSL only — skipping on Windows.'
}

function Install-Tig
{
    Write-Host ''
    Write-Info '=== Tig ==='
    Invoke-HearthApply tig
}

function Install-Tmux
{
    Write-Host ''
    Write-Info '=== Tmux ==='
    Write-Warn 'Tmux module is Linux/WSL only — skipping on Windows.'
}

function Install-Zellij
{
    Write-Host ''
    Write-Info '=== Zellij ==='
    Invoke-HearthApply zellij
}

function Install-Psmux
{
    Write-Host ''
    Write-Info '=== psmux (native-Windows tmux) ==='
    Invoke-HearthApply psmux
    if (-not (Get-Command -Name psmux -ErrorAction Ignore))
    {
        Write-Warn 'psmux not found. Install with: winget install marlocarlo.psmux'
    }
    else
    {
        Write-Ok 'psmux is installed.'
    }
}

function Install-Herdr
{
    Write-Host ''
    Write-Info '=== Herdr (terminal workspace manager for AI agents) ==='
    # Herdr reads ~/.config/herdr/config.toml on every platform including Windows
    # (verified from the server log's own path output) — it does not use %APPDATA%.
    # Only config.toml is linked, NOT the whole directory: herdr keeps its runtime
    # state (session.json, herdr.sock, *.log) alongside it, which must stay untracked.
    Invoke-HearthApply herdr

    if (-not (Get-Command -Name herdr -ErrorAction Ignore))
    {
        Write-Warn 'herdr not found on PATH. Install from https://herdr.dev'
    }
    else
    {
        Write-Ok 'herdr is installed.'
        Write-Info 'Validate with: herdr config check   Apply live with: herdr server reload-config'

        # Wire herdr's agent-state hooks into the installed AI agents so herdr can track each
        # pane's live agent session. `herdr integration install <agent>` is idempotent (a re-run
        # is a verified no-op) and writes agent-side files herdr manages itself — the hook script
        # (~/.claude/hooks, ~/.codex) plus its registration in that agent's settings — so nothing
        # is vendored here; setup regenerates it per machine with correct paths. Only agents
        # actually on PATH are wired. pi is omitted: `herdr integration install pi` reports "not
        # supported on Windows" (it is wired on Linux by setup.sh instead).
        foreach ($agent in @('claude', 'codex'))
        {
            if (-not (Get-Command -Name $agent -ErrorAction Ignore)) { continue }
            if ($DryRun)
            {
                Write-Info "[DRY RUN] herdr integration install $agent"
                continue
            }
            herdr integration install $agent *>$null
            if ($LASTEXITCODE -eq 0)
            {
                Write-Ok "Integration: $agent wired to herdr"
            }
            else
            {
                Write-Warn "herdr integration install $agent failed (exit $LASTEXITCODE)"
            }
        }
    }
}

function Install-Yazi
{
    Write-Host ''
    Write-Info '=== Yazi ==='
    Invoke-HearthApply yazi
    if (-not (Get-Command -Name yazi -ErrorAction Ignore))
    {
        Write-Warn 'yazi not found. Install with: winget install sxyazi.yazi'
    }
    else
    {
        Write-Ok 'yazi is installed.'
    }
    Write-Info 'After setup, install flavors:'
    Write-Info '  ya pkg add yazi-rs/flavors:catppuccin-mocha'
    Write-Info '  ya pkg add yazi-rs/flavors:catppuccin-latte'
}

function Install-Curl
{
    Write-Host ''
    Write-Info '=== Curl ==='
    Invoke-HearthApply curl
}

function Install-WindowsTerminal
{
    Write-Host ''
    Write-Info '=== Windows Terminal ==='
    $wtState = Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState'
    if (-not (Test-Path $wtState))
    {
        Write-Warn 'Windows Terminal not found — skipping.'
        return
    }
    Invoke-HearthApply windowsterminal
}

function Install-Lazygit
{
    Write-Host ''
    Write-Info '=== Lazygit ==='
    Write-Info 'Config is loaded via $env:LG_CONFIG_FILE set in the PowerShell profile — no files to copy.'
    Write-Info "Base:  $(Join-Path $Dotfiles 'lazygit\config.yml')"
    Write-Info "Theme: lazygit\theme-mocha.yml or theme-latte.yml (selected at profile load from OS theme)"
    if (-not (Get-Command -Name lazygit -ErrorAction Ignore))
    {
        Write-Warn 'lazygit not found. Install with: winget install JesseDuffield.lazygit'
    }
    else
    {
        Write-Ok 'lazygit is installed.'
    }
}

function Install-Winget
{
    Write-Host ''
    Write-Info '=== winget packages ==='
    Write-Info 'Run the bootstrap script to install curated packages on a new machine:'
    Write-Info "  $(Join-Path $Dotfiles 'winget\packages.ps1') [-DryRun]"
    Write-Info 'Or use winget import:'
    Write-Info "  winget import -i $(Join-Path $Dotfiles 'winget\packages.json') --ignore-unavailable"
}

function Install-VSCode
{
    Write-Host ''
    Write-Info '=== VSCode ==='
    Write-Info 'Settings are managed by VSCode Settings Sync — no files to copy.'
    Write-Info "Reference snapshot: $(Join-Path $Dotfiles 'vscode\settings.json')"
    Write-Info 'Machine-specific settings (not synced) must be configured locally:'
    Write-Info '  dotnetAcquisitionExtension.existingDotnetPath'
    Write-Info '  dev.containers.dockerPath'
    Write-Info '  mssql.connections / mssql.connectionGroups'
    Write-Info '  github-actions.use-enterprise'
    if (-not (Get-Command -Name code -ErrorAction Ignore))
    {
        Write-Warn 'VSCode not found in PATH. Install from https://code.visualstudio.com/'
    }
    else
    {
        Write-Ok 'VSCode is installed.'
    }
}

function Install-Bat
{
    Write-Host ''
    Write-Info '=== bat ==='
    Write-Info 'Config is loaded via $env:BAT_CONFIG_PATH set in the PowerShell profile — no files to copy.'
    Write-Info "Config: $(Join-Path $Dotfiles 'bat\config')"
    $batCmd = Get-Command -Name bat -ErrorAction Ignore
    if (-not $batCmd)
    {
        Write-Warn 'bat not found. Install with: winget install sharkdp.bat'
        return
    }
    Write-Ok 'bat is installed.'

    Install-BatCatppuccinTheme -BatCmd $batCmd
}

# bat doesn't ship the Catppuccin themes the PowerShell profile selects via $env:BAT_THEME
# ('Catppuccin Mocha' / 'Catppuccin Latte' — see Microsoft.PowerShell_profile.ps1) — without
# this, a fresh machine gets a "theme not found" warning from bat and falls back to its
# default. Downloads the two .tmTheme files from the official catppuccin/bat repo into bat's
# own theme directory when missing, then rebuilds bat's theme cache — but only when a theme
# was actually added, so a re-run with both themes already present costs nothing.
#
# Split out from Install-Bat (and takes $BatCmd as a param rather than re-resolving it) so a
# test can call the theme-dir-resolution/skip logic directly against a shimmed `bat` on PATH
# without needing a real bat install or network access.
function Install-BatCatppuccinTheme ([System.Management.Automation.CommandInfo]$BatCmd)
{
    # bat's own convention: `bat --config-dir`/themes is where it looks for user themes.
    $configDir = (& $BatCmd --config-dir | Select-Object -First 1)
    if (-not $configDir)
    {
        Write-Warn 'Could not determine `bat --config-dir` — skipping Catppuccin theme provisioning.'
        return
    }
    $themesDir = Join-Path $configDir 'themes'

    # https://github.com/catppuccin/bat/tree/main/themes — raw file per flavor, %20 for the space.
    $themes = @(
        @{ Name = 'Catppuccin Mocha'; Url = 'https://raw.githubusercontent.com/catppuccin/bat/main/themes/Catppuccin%20Mocha.tmTheme' }
        @{ Name = 'Catppuccin Latte'; Url = 'https://raw.githubusercontent.com/catppuccin/bat/main/themes/Catppuccin%20Latte.tmTheme' }
    )

    $added = $false
    $missing = $false
    foreach ($theme in $themes)
    {
        $dest = Join-Path $themesDir "$($theme.Name).tmTheme"
        if (Test-Path -LiteralPath $dest)
        {
            Write-Ok "Theme:      $dest (already present)"
            continue
        }
        $missing = $true
        if ($DryRun)
        {
            Write-Info "[DRY RUN] would download $($theme.Url) -> $dest"
            continue
        }
        if (-not (Test-Path $themesDir))
        {
            New-Item -ItemType Directory -Path $themesDir -Force | Out-Null
            Write-Info "Created:    $themesDir"
        }
        # Fails open, like Install-Codex's installer download: a blocked/offline network must
        # not abort the rest of -Module all, just leave bat on its (warn-and-fall-back) default.
        try
        {
            Invoke-WebRequest -Uri $theme.Url -OutFile $dest -ErrorAction Stop
            Write-Ok "Downloaded: $dest"
            $added = $true
        }
        catch
        {
            Write-Warn "Could not download '$($theme.Name)' theme ($($_.Exception.Message))."
            Write-Warn "  bat will warn and fall back to its default theme until this succeeds — re-run this module, or download manually (see bat/README.md)."
        }
    }

    if ($DryRun)
    {
        if ($missing) { Write-Info '[DRY RUN] would run: bat cache --build' }
        return
    }
    if ($added)
    {
        & $BatCmd cache --build
        Write-Ok 'Rebuilt bat theme cache (bat cache --build).'
    }
}

function Get-ClaudeCli
{
    $command = Get-Command -Name claude -ErrorAction Ignore
    if ($command) { return $command }

    # The native installer places the executable here, but a running PowerShell process may not
    # have received the PATH update made by the installer. Refresh this process before gating
    # configuration so a successful bootstrap is usable immediately.
    $nativeBin = Join-Path $HOME '.local\bin'
    $nativeExe = Join-Path $nativeBin 'claude.exe'
    if (Test-Path -LiteralPath $nativeExe -PathType Leaf)
    {
        $pathParts = @($env:PATH -split [IO.Path]::PathSeparator)
        if ($nativeBin -notin $pathParts) { $env:PATH = "$nativeBin$([IO.Path]::PathSeparator)$env:PATH" }
        return Get-Command -Name claude -ErrorAction SilentlyContinue
    }
    return $null
}

function Confirm-ClaudeCli
{
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingInvokeExpression', '',
        Justification = 'The vendor installer is published as a script to evaluate (irm | iex)')]
    param()
    if (Get-ClaudeCli)
    {
        Write-Ok 'Claude Code CLI is already installed.'
        return $true
    }
    if ($DryRun)
    {
        Write-Info '[DRY RUN] would install Claude Code CLI via https://claude.ai/install.ps1'
        return $true
    }

    Write-Info 'Claude Code CLI not found — installing via the native installer...'
    try
    {
        # Supported Windows install path; deliberately do not use npm/Volta.
        $installer = Invoke-RestMethod -Uri 'https://claude.ai/install.ps1' -ErrorAction Stop
        if (-not $installer) { throw 'The native installer returned an empty response.' }
        Invoke-Expression $installer
    }
    catch
    {
        Write-Fail "Claude Code CLI bootstrap failed: $($_.Exception.Message)"
    }

    if (-not (Get-ClaudeCli))
    {
        Write-Fail 'Claude setup stopped before configuration or projection because the CLI is unavailable.'
        Write-Info 'Install it manually with: irm https://claude.ai/install.ps1 | iex'
        Write-Info 'Then verify `claude` is on PATH and re-run: .\setup.ps1 -Module claude'
        return $false
    }
    Write-Ok 'Claude Code CLI installed.'
    return $true
}

function Install-Claude
{
    Write-Host ''
    Write-Info '=== Claude Code ==='
    if (-not (Confirm-ClaudeCli)) { return }
    Invoke-HearthApply claude
}

function Install-Pi
{
    Write-Host ''
    Write-Info '=== Pi ==='

    # Do not touch Pi state until the executable is available. This makes a failed bootstrap
    # safe to retry and prevents a partial configuration from looking like a valid install.
    if (Get-Command -Name pi -ErrorAction Ignore)
    {
        Write-Ok 'pi is already installed.'
    }
    elseif ($DryRun)
    {
        Write-Info '[DRY RUN] would install Pi via npm (@earendil-works/pi-coding-agent)'
    }
    else
    {
        if (-not (Get-Command -Name npm -ErrorAction Ignore))
        {
            Write-Fail 'npm not found — Pi setup stopped before changing Pi configuration.'
            return
        }
        Write-Info 'Installing Pi via npm...'
        & npm install --global '@earendil-works/pi-coding-agent'
        if ($LASTEXITCODE -ne 0 -or -not (Get-Command -Name pi -ErrorAction Ignore))
        {
            Write-Fail 'Pi installation failed — no Pi configuration or resources were changed.'
            return
        }
        Write-Ok 'Pi installed.'
    }

    $piSettings = Get-Content (Join-Path $Dotfiles 'pi\settings.json') -Raw | ConvertFrom-Json
    # Install packages before hearth places the tracked configuration. If a pinned package
    # fails, the return below leaves the existing Pi configuration and resources untouched.
    foreach ($package in @($piSettings.packages))
    {
        if ($DryRun)
        {
            Write-Info "[DRY RUN] pi install $package"
            continue
        }
        & pi install $package
        if ($LASTEXITCODE -ne 0)
        {
            Write-Fail "Pi package install failed for $package — repository resources were not projected."
            return
        }
    }
    Invoke-HearthApply pi
}

function Confirm-CodexCli
{
    if (Get-Command -Name codex -ErrorAction Ignore)
    {
        Write-Ok 'codex is already installed.'
        return $true
    }
    if ($DryRun)
    {
        Write-Info '[DRY RUN] would install Codex CLI via native installer (https://chatgpt.com/codex/install.ps1)'
        return $true
    }

    Write-Info 'Installing Codex CLI (native installer)...'
    $installer = Join-Path $env:TEMP 'codex-install.ps1'
    try
    {
        Invoke-RestMethod -Uri 'https://chatgpt.com/codex/install.ps1' -OutFile $installer
        & $installer
    }
    catch
    {
        Write-Fail "Codex CLI install failed: $($_.Exception.Message)"
    }
    finally
    {
        Remove-Item -Path $installer -Force -ErrorAction Ignore
    }

    if (-not (Get-Command -Name codex -ErrorAction Ignore))
    {
        Write-Fail 'Codex setup stopped before configuration or projection because the executable is unavailable.'
        Write-Info 'Install it manually with: irm https://chatgpt.com/codex/install.ps1 | iex'
        Write-Info 'Then verify `codex` is on PATH and re-run: .\setup.ps1 -Module codex'
        return $false
    }
    Write-Ok 'codex installed.'
    return $true
}

function Resolve-CodexGuardrailBash
{
    # Codex CLI executes command hooks with no shell field, so on Windows a bare `bash` in the
    # tracked hooks.json fragment resolves through normal PATH search — on a machine with WSL
    # installed (the common case) that is C:\Windows\System32\bash.exe, the WSL launcher, where
    # the guardrail script does not exist. Resolve a real Git-for-Windows bash.exe instead.
    $candidates = [System.Collections.Generic.List[string]]::new()

    $gitCmd = Get-Command -Name git -ErrorAction Ignore
    if ($gitCmd)
    {
        $gitBinDir = Split-Path $gitCmd.Source
        # cmd\git.exe layout -> ..\..\bin\bash.exe; bin\git.exe layout -> ..\bin\bash.exe.
        $candidates.Add((Join-Path $gitBinDir '..\..\bin\bash.exe'))
        $candidates.Add((Join-Path $gitBinDir '..\bin\bash.exe'))
    }
    $candidates.Add((Join-Path $env:ProgramFiles 'Git\bin\bash.exe'))
    if (${env:ProgramFiles(x86)})
    {
        $candidates.Add((Join-Path ${env:ProgramFiles(x86)} 'Git\bin\bash.exe'))
    }
    $candidates.Add((Join-Path $env:LocalAppData 'Programs\Git\bin\bash.exe'))

    foreach ($candidate in $candidates)
    {
        try
        {
            $resolved = (Resolve-Path -LiteralPath $candidate -ErrorAction Stop).Path
        }
        catch
        {
            continue
        }
        if ($resolved -match '(?i)\\(System32|WindowsApps)\\') { continue }
        return $resolved
    }
    return $null
}

function Install-Codex
{
    Write-Host ''
    Write-Info '=== Codex CLI ==='

    # 1. Install the Codex CLI via OpenAI's native installer (self-updating), mirroring the
    #    claude module's native-install decision. A failed install stops before any Codex
    #    configuration or resource projection (see Confirm-CodexCli / Confirm-ClaudeCli).
    if (-not (Confirm-CodexCli))
    {
        return
    }

    # 2. Config (standalone posture: workspace-write + on-request), shared conventions, the
    #    guardrail hook scripts and their data files, and skills: hearth.jsonc's codex module.
    Invoke-HearthApply codex
    $codexDir = Join-Path $env:USERPROFILE '.codex'
    # The findings store that config.toml's writable_roots names; the sandbox needs it to exist.
    $findingsStore = Join-Path $codexDir 'findings-store'
    if (-not (Test-Path $findingsStore))
    {
        if ($DryRun)
        {
            Write-Info "[DRY RUN] would create: $findingsStore"
        }
        else
        {
            New-Item -ItemType Directory -Path $findingsStore -Force | Out-Null
            Write-Info "Created:    $findingsStore"
        }
    }

    # 3. Hooks: the git guardrail (issue #170) and AI-reference (issue #219) PreToolUse hooks
    #    and the project-brain SessionStart hook. hearth places their scripts, but
    #    ~/.codex/hooks.json is merged, not copied: herdr's own installer (`herdr integration
    #    install codex`) may already own a SessionStart entry there. This merges both
    #    hooks.PreToolUse and hooks.SessionStart: it keeps every entry that is not this
    #    install's own, appends or replaces only its own, and leaves every other key untouched.
    $hooksJsonDest = Join-Path $codexDir 'hooks.json'
    $hooksJsonSource = Join-Path $Dotfiles 'codex\hooks.json'
    if ($DryRun)
    {
        Write-Info "[DRY RUN] would merge hooks.PreToolUse and hooks.SessionStart from $hooksJsonSource into $hooksJsonDest"
    }
    else
    {
        $sourceHooks = Get-Content -LiteralPath $hooksJsonSource -Raw | ConvertFrom-Json -AsHashtable
        # Skip only the guardrail's own PreToolUse merge when no real bash can be resolved — see
        # below. This gate must not also block the unrelated project-brain SessionStart merge:
        # session-start.ps1 is pwsh, not bash, and fails safe (exit 0) on any error, so it carries
        # none of the "broken bash path breaks every Bash call" risk the guardrail gate exists for.
        $skipGuardrailMerge = $false
        # AI-reference hard-block hook (issue #219) — same "would fail closed on every Bash
        # call if merged-but-broken" risk as the guardrail gate above, but for a different
        # cause: ai-reference-guard.sh denies unconditionally when its wordlist is missing.
        # Independent skip flag so one guardrail's install problem doesn't block the other's.
        $skipAiReferenceGuardMerge = $false
        $aiReferenceGuardSource = Join-Path $Dotfiles 'codex\ai-reference-guard.sh'
        $bannedTermsSource = Join-Path $Dotfiles 'ai-agents\_shared\banned-ai-terms.txt'
        if (-not (Test-Path -LiteralPath $aiReferenceGuardSource) -or -not (Test-Path -LiteralPath $bannedTermsSource))
        {
            Write-Warn 'ai-reference-guard.sh or its wordlist not found — skipping the AI-reference PreToolUse merge (a merged-but-broken entry fails closed on every Codex Bash call). Re-run once both exist: .\setup.ps1 -Module codex'
            $skipAiReferenceGuardMerge = $true
        }
        # block-dangerous-git.sh denies every git command when destructive-git-rules.json is
        # missing (placed beside it by hearth), so skip its merge for the same reason.
        $destructiveGitRulesSource = Join-Path $Dotfiles 'ai-agents\_shared\destructive-git-rules.json'
        if (-not (Test-Path -LiteralPath $destructiveGitRulesSource))
        {
            Write-Warn 'destructive-git-rules.json not found — skipping the git guardrail PreToolUse merge (a merged-but-broken entry denies every git command). Re-run once it exists: .\setup.ps1 -Module codex'
            $skipGuardrailMerge = $true
        }
        # On Windows, rewrite each tracked `bash ~/.codex/<script>.sh` command to a resolved
        # absolute Git-for-Windows bash.exe + absolute script path — see Resolve-CodexGuardrailBash.
        # setup.sh's merge_codex_hooks does the Linux equivalent (an absolute script path,
        # no bash lookup). Modify the source fragment's own entries before they are assigned
        # into $merged below.
        #
        # Per-hook by the SCRIPT'S OWN FILENAME, not a single hardcoded block-dangerous-git.sh
        # path: a prior version of this rewrite blindly repointed every `^bash\s` hook to
        # block-dangerous-git.sh's resolved path, which would have silently rewired
        # ai-reference-guard.sh's own entry onto the wrong script the moment a second
        # `bash ~/...` PreToolUse hook was added (issue #219).
        if ($IsWindows)
        {
            $bashPath = Resolve-CodexGuardrailBash
            if (-not $bashPath)
            {
                Write-Warn 'No Git-for-Windows bash.exe found — skipping the guardrail PreToolUse merge (a merged-but-broken guardrail entry would make every Codex Bash call fail; leaving it absent is safer). Install Git for Windows, then re-run: .\setup.ps1 -Module codex'
                $skipGuardrailMerge = $true
                $skipAiReferenceGuardMerge = $true
            }
            else
            {
                $bashPathForward = $bashPath -replace '\\', '/'
                foreach ($entry in $sourceHooks.hooks.PreToolUse)
                {
                    foreach ($hook in $entry.hooks)
                    {
                        if ($hook.command -match '^bash\s+\S*[\\/](?<file>[^\\/]+)$')
                        {
                            $scriptPath = (Join-Path $codexDir $Matches['file']) -replace '\\', '/'
                            $hook.command = "`"$bashPathForward`" `"$scriptPath`""
                        }
                    }
                }
            }
        }
        # Codex CLI executes command hooks with no shell field, so the tracked `~/...` placeholder
        # in the project-brain SessionStart entry never expands — rewrite it to the resolved
        # absolute installed script path, same reasoning as the guardrail's bash rewrite above.
        # hearth places the skills from the tracked source, so the merged hook only resolves if
        # that source script exists: check it, mirroring the guardrail branch's fail-safe
        # pattern above.
        $skipSessionStartMerge = $false
        $sessionStartSource = Join-Path $Dotfiles 'ai-agents\skills\project-brain\scripts\session-start.ps1'
        if (-not (Test-Path -LiteralPath $sessionStartSource))
        {
            Write-Warn "project-brain session-start.ps1 not found at $sessionStartSource — skipping the SessionStart merge (a merged-but-broken entry would fail every session)."
            $skipSessionStartMerge = $true
        }
        else
        {
            $sessionStartScript = Join-Path $codexDir 'skills\project-brain\scripts\session-start.ps1'
            foreach ($entry in $sourceHooks.hooks.SessionStart)
            {
                foreach ($hook in $entry.hooks)
                {
                    if ($hook.command -match 'project-brain[\\/]scripts[\\/]session-start\.ps1')
                    {
                        $hook.command = "pwsh -NoProfile -File `"$sessionStartScript`""
                    }
                }
            }
        }

        $merged = if (Test-Path -LiteralPath $hooksJsonDest)
        {
            Get-Content -LiteralPath $hooksJsonDest -Raw | ConvertFrom-Json -AsHashtable
        }
        else
        {
            @{ hooks = @{} }
        }
        if (-not $merged.hooks) { $merged.hooks = @{} }

        # Two independent, sequential merge passes — one per guardrail script — so each can be
        # skipped on its own without disturbing the other's entry or any foreign entry. Each pass
        # re-reads $merged.hooks.PreToolUse (updated by the prior pass) so they compose safely.
        if (-not $skipGuardrailMerge)
        {
            $existingPreToolUse = if ($merged.hooks.ContainsKey('PreToolUse') -and $merged.hooks.PreToolUse)
            {
                @($merged.hooks.PreToolUse)
            }
            else
            {
                @()
            }
            # Filter at the individual-hook level, not the whole-entry level: an entry mixing a
            # foreign hook alongside a stale block-dangerous-git.sh hook must keep its foreign
            # hook, not lose the whole entry (mirrors the SessionStart merge below).
            $foreignEntries = foreach ($entry in $existingPreToolUse)
            {
                $keptHooks = @($entry.hooks | Where-Object { $_.command -notmatch 'block-dangerous-git\.sh' })
                if ($keptHooks)
                {
                    $entry.hooks = $keptHooks
                    $entry
                }
            }
            $dangerousGitEntries = @($sourceHooks.hooks.PreToolUse) | Where-Object {
                $_.hooks | Where-Object { $_.command -match 'block-dangerous-git\.sh' }
            }
            $merged.hooks.PreToolUse = @($foreignEntries) + @($dangerousGitEntries)
        }
        if (-not $skipAiReferenceGuardMerge)
        {
            $existingPreToolUse = if ($merged.hooks.ContainsKey('PreToolUse') -and $merged.hooks.PreToolUse)
            {
                @($merged.hooks.PreToolUse)
            }
            else
            {
                @()
            }
            # Filter at the individual-hook level, not the whole-entry level: an entry mixing a
            # foreign hook alongside a stale ai-reference-guard.sh hook must keep its foreign
            # hook, not lose the whole entry (mirrors the SessionStart merge below).
            $foreignEntries = foreach ($entry in $existingPreToolUse)
            {
                $keptHooks = @($entry.hooks | Where-Object { $_.command -notmatch 'ai-reference-guard\.sh' })
                if ($keptHooks)
                {
                    $entry.hooks = $keptHooks
                    $entry
                }
            }
            $aiReferenceEntries = @($sourceHooks.hooks.PreToolUse) | Where-Object {
                $_.hooks | Where-Object { $_.command -match 'ai-reference-guard\.sh' }
            }
            $merged.hooks.PreToolUse = @($foreignEntries) + @($aiReferenceEntries)
        }

        $existingSessionStart = if ($merged.hooks.ContainsKey('SessionStart') -and $merged.hooks.SessionStart)
        {
            @($merged.hooks.SessionStart)
        }
        else
        {
            @()
        }
        # Filter at the individual-hook level, not the whole-entry level: an entry mixing a
        # foreign hook alongside a project-brain hook must keep its foreign hook, not lose the
        # whole entry. (The PreToolUse merges above use the same per-hook filtering.)
        $foreignSessionStart = foreach ($entry in $existingSessionStart)
        {
            $keptHooks = @($entry.hooks | Where-Object { $_.command -notmatch 'project-brain[\\/]scripts[\\/]session-start\.ps1' })
            if ($keptHooks)
            {
                $entry.hooks = $keptHooks
                $entry
            }
        }
        $merged.hooks.SessionStart = if ($skipSessionStartMerge)
        {
            @($foreignSessionStart)
        }
        else
        {
            @($foreignSessionStart) + @($sourceHooks.hooks.SessionStart)
        }

        $null = Backup-Existing $hooksJsonDest
        $dir = Split-Path $hooksJsonDest
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        ($merged | ConvertTo-Json -Depth 10) | Set-Content -LiteralPath $hooksJsonDest
        $mergedKeys = @(if ((-not $skipGuardrailMerge) -or (-not $skipAiReferenceGuardMerge)) { 'hooks.PreToolUse' }) + @(if (-not $skipSessionStartMerge) { 'hooks.SessionStart' })
        if ($mergedKeys)
        {
            Write-Ok "Merged:     $hooksJsonDest ($($mergedKeys -join ', '))"
        }
        else
        {
            Write-Ok "Updated:    $hooksJsonDest (no keys merged — both guardrail and SessionStart merges skipped)"
        }
    }

    # 5. Remove the user-scope `codex` MCP entry that earlier setups registered. Codex 0.174.0 has
    #    no MCP server mode (`codex mcp-server` starts the interactive CLI and fails without a
    #    terminal), so the entry only fails at each Claude Code start. Second opinions call
    #    `codex exec` read-only instead (ai-agents/skills/_shared/reviewer-models.md). Requires the
    #    Claude settings file too: its absence means the claude module has not run yet.
    $claudeSettingsPath = Join-Path $env:USERPROFILE '.claude\settings.json'
    if (-not (Get-Command -Name claude -ErrorAction Ignore))
    {
        Write-Warn 'claude CLI not found — skipping the Codex MCP cleanup. Install the claude module first.'
    }
    elseif (-not (Test-Path -LiteralPath $claudeSettingsPath))
    {
        Write-Warn 'Claude settings file not found — skipping the Codex MCP cleanup. Install the claude module first.'
    }
    elseif ($DryRun)
    {
        Write-Info '[DRY RUN] would remove the stale user-scope MCP entry: claude mcp remove --scope user codex'
    }
    else
    {
        # Native command: a non-zero exit when no entry exists is benign and does not throw.
        & claude mcp remove --scope user codex 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0)
        {
            Write-Ok 'Removed the stale user-scope Codex MCP entry.'
        }
    }

    Write-Info 'Next: run `codex login` (interactive ChatGPT-account OAuth) to authenticate.'
}

function Install-AiAgents
{
    Write-Host ''
    Write-Info '=== AI Agents (composite: Claude, Codex, Pi) ==='
    # Orchestrates the existing claude/codex/pi modules without duplicating their projection
    # logic. Order matters: Install-Codex's Codex MCP cleanup (step 5) gates on
    # ~/.claude/settings.json already existing, so Claude must project first.
    Install-Claude
    Install-Codex
    # Pi is the least stable of the three (npm-installed, third-party CLI) — an unanticipated
    # error here must not take down Claude/Codex projection that already ran, nor abort modules
    # listed after this one in the same invocation.
    try
    {
        Install-Pi
    }
    catch
    {
        Write-Fail "Pi setup failed unexpectedly: $($_.Exception.Message)"
    }
}

function Install-Context7
{
    Write-Host ''
    Write-Info '=== Context7 (up-to-date library-docs MCP for Claude Code) ==='

    # Context7 is a hosted docs service — nothing to install locally. Register it as a user-scope
    # remote HTTP MCP in Claude Code (~/.claude.json, not a tracked file), mirroring the codex
    # registrations. No API key is required for basic use; set $env:CONTEXT7_API_KEY (free key from
    # context7.com/dashboard) before running to raise rate limits — it is passed as a request header
    # and lives only in ~/.claude.json, never in the repo. Idempotent: remove any prior entry first.
    if (-not (Get-Command -Name claude -ErrorAction Ignore))
    {
        Write-Warn 'claude CLI not found — skipping MCP registration. Install the claude module first.'
        return
    }

    $endpoint = 'https://mcp.context7.com/mcp'
    $addArgs = @('mcp', 'add', '--scope', 'user', '--transport', 'http', 'context7', $endpoint)
    if ($env:CONTEXT7_API_KEY)
    {
        $addArgs += @('--header', "CONTEXT7_API_KEY: $env:CONTEXT7_API_KEY")
    }

    if ($DryRun)
    {
        $keyNote = if ($env:CONTEXT7_API_KEY) { ' (with API-key header)' } else { ' (anonymous — no API key)' }
        Write-Info "[DRY RUN] would register user-scope MCP: claude mcp add --scope user --transport http context7 $endpoint$keyNote"
        return
    }

    # Native command: a non-zero exit when no prior entry exists is benign and does not throw.
    & claude mcp remove --scope user context7 2>$null | Out-Null
    & claude @addArgs
    if ($LASTEXITCODE -ne 0)
    {
        Write-Fail "claude mcp add failed (exit $LASTEXITCODE)."
        return
    }
    if ($env:CONTEXT7_API_KEY)
    {
        Write-Ok 'Registered Context7 MCP (user scope, with API-key header).'
    }
    else
    {
        Write-Ok 'Registered Context7 MCP (user scope, anonymous).'
        Write-Info 'Optional: set $env:CONTEXT7_API_KEY (free key from https://context7.com/dashboard) and re-run for higher rate limits.'
    }
}

function Install-Fastmail
{
    Write-Host ''
    Write-Info '=== Fastmail (official email/calendar/contacts MCP for Claude Code) ==='

    # Fastmail's official MCP server is hosted — nothing to install locally. Register it as a user-scope
    # remote HTTP MCP in Claude Code (~/.claude.json, not a tracked file), mirroring the context7
    # registrations. Unlike context7 (API-key header), Fastmail authenticates via OAuth 2.0, so this
    # registers the endpoint only — the browser consent is a separate one-time `claude mcp login fastmail`
    # step (like `codex login`). Read-only vs write vs send is an access tier chosen on Fastmail's consent
    # screen; it is not a pin-able OAuth scope, so the CLI cannot enforce it. Idempotent: remove-then-add
    # rewrites only the config entry — OAuth credentials are managed separately via login/logout, so
    # re-running never silently revokes auth.
    if (-not (Get-Command -Name claude -ErrorAction Ignore))
    {
        Write-Warn 'claude CLI not found — skipping MCP registration. Install the claude module first.'
        return
    }

    $endpoint = 'https://api.fastmail.com/mcp'

    if ($DryRun)
    {
        Write-Info "[DRY RUN] would register user-scope MCP: claude mcp add --scope user --transport http fastmail $endpoint"
        return
    }

    # Native command: a non-zero exit when no prior entry exists is benign and does not throw.
    & claude mcp remove --scope user fastmail 2>$null | Out-Null
    & claude mcp add --scope user --transport http fastmail $endpoint
    if ($LASTEXITCODE -ne 0)
    {
        Write-Fail "claude mcp add failed (exit $LASTEXITCODE)."
        return
    }
    Write-Ok 'Registered Fastmail MCP (user scope).'
    Write-Info 'Next: run `claude mcp login fastmail`, complete the browser OAuth, and choose Read-only on the consent screen.'
    Write-Info 'Then start a new session to load it. Verify with `claude mcp get fastmail`; reset auth with `claude mcp logout fastmail`.'
}

function Install-Langservers
{
    Write-Host ''
    Write-Info '=== Language servers (JSON / YAML / Azure Pipelines / Bash) ==='

    # Neovim enables jsonls, yamlls and azure_pipelines_ls unconditionally (nvim/lua/config/lsp.lua),
    # so without these binaries every JSON/YAML buffer prints a spawn failure. Each package is paired
    # with the binary nvim-lspconfig's cmd actually spawns — vscode-langservers-extracted is a bundle
    # whose JSON server is the only one wired up here (its HTML/CSS/ESLint servers come along
    # incidentally), so its package and binary names differ.
    #
    # Installed through Volta, the machine's Node toolchain manager (Volta.Volta, from the winget
    # module) rather than `npm install -g`: under Volta a bare global npm install does not produce
    # working shims. Verified — all three shim cleanly into Volta's bin dir.
    # The list is the Volta entries of nvim/language-servers.json, which the offline installer
    # (nvim/offline/Install-NvimServers.ps1) also reads.
    $allServers = (Get-Content (Join-Path $Dotfiles 'nvim/language-servers.json') -Raw | ConvertFrom-Json).servers
    $servers = @($allServers | Where-Object installer -EQ 'volta')

    # The dry run reports which packages this module OWNS, not which the machine happens to have,
    # so it stays deterministic once they are installed. Hence it sits ahead of both the volta
    # lookup and the per-package presence check below — unlike Install-Bat, whose dry-run output
    # is deliberately machine-dependent.
    if ($DryRun)
    {
        foreach ($server in $servers)
        {
            Write-Info "[DRY RUN] would run: volta install $($server.Package)"
        }
        return
    }

    # Warn and skip, never fail: one missing toolchain must not abort an otherwise good -Module all.
    if (-not (Get-Command -Name volta -ErrorAction Ignore))
    {
        Write-Warn 'volta not found — install the winget module first (Volta.Volta), then re-run this module.'
        return
    }

    foreach ($server in $servers)
    {
        if (Get-Command -Name $server.Binary -ErrorAction Ignore)
        {
            Write-Ok "Language server: $($server.Binary) (already installed)"
            continue
        }
        & volta install $server.Package
        if ($LASTEXITCODE -eq 0)
        {
            Write-Ok "Language server: installed $($server.Package)"
        }
        else
        {
            Write-Fail "volta install $($server.Package) failed (exit $LASTEXITCODE)."
        }
    }
}

function Install-BicepTools
{
    Write-Host ''
    Write-Info '=== Bicep tools (language server and MCP) ==='

    # Microsoft publishes the Bicep language server as a .NET global tool (learn.microsoft.com/
    # azure/azure-resource-manager/bicep/install), documented for AI coding tools and other LSP
    # clients. The Bicep MCP server is registered for Claude Code below; Codex registers the same
    # pinned version in codex/config.toml.
    $allServers = (Get-Content (Join-Path $Dotfiles 'nvim/language-servers.json') -Raw | ConvertFrom-Json).servers
    $package = ($allServers | Where-Object name -EQ 'bicep').package

    if ($DryRun)
    {
        Write-Info "[DRY RUN] would run: dotnet tool install --global $package"
        Write-Info "[DRY RUN] would register user-scope MCP: claude mcp add --scope user --transport stdio bicep -- dnx -y $BicepMcpPackage"
        return
    }

    # Warn and skip, never fail: one missing toolchain must not abort an otherwise good -Module all.
    # On a bare machine the winget module only PRINTS the .NET SDK bootstrap command — it installs
    # nothing — so `dotnet` is absent until winget/packages.ps1 has actually been run; a re-run of
    # this module afterwards picks it up, same as the langservers/Volta two-run caveat.
    if (-not (Get-Command -Name dotnet -ErrorAction Ignore))
    {
        Write-Warn 'dotnet not found — install the winget module first (the .NET SDK), then re-run this module.'
        return
    }

    # Idempotency via `dotnet tool list --global`, not `Get-Command bicep-ls` — a PATH probe
    # conflates "installed" with "discoverable in this shell", so a rerun in a shell with a stale
    # PATH would attempt a reinstall of an already-installed tool.
    $installedTools = & dotnet tool list --global 2>$null | Out-String
    if ($installedTools -match [regex]::Escape($package.ToLowerInvariant()))
    {
        Write-Ok "Bicep language server: $package (already installed)"
    }
    else
    {
        & dotnet tool install --global $package
        if ($LASTEXITCODE -eq 0)
        {
            Write-Ok "Bicep language server: installed $package"
        }
        else
        {
            Write-Fail "dotnet tool install --global $package failed (exit $LASTEXITCODE)."
        }
    }

    Register-BicepMcp
}

function Register-BicepMcp
{
    # dnx ships with the .NET 10 SDK and fetches the pinned server from NuGet on first start. The
    # server runs locally and cannot deploy. Idempotent: remove any prior entry first.
    if (-not (Get-Command -Name claude -ErrorAction Ignore))
    {
        Write-Warn 'claude CLI not found — skipping the Bicep MCP registration. Install the claude module first.'
        return
    }
    if (-not (Get-Command -Name dnx -ErrorAction Ignore))
    {
        Write-Warn 'dnx not found — the Bicep MCP needs the .NET 10 SDK. Install it, then re-run this module.'
        return
    }

    & claude mcp remove --scope user bicep 2>$null | Out-Null
    & claude mcp add --scope user --transport stdio bicep -- dnx -y $BicepMcpPackage
    if ($LASTEXITCODE -ne 0)
    {
        Write-Fail "claude mcp add failed (exit $LASTEXITCODE)."
        return
    }
    Write-Ok "Registered Bicep MCP (user scope, $BicepMcpPackage)."
}

function Install-Bicep
{
    Write-Host ''
    Write-Info '=== Bicep CLI ==='

    # The standalone Bicep CLI (issue #168). On Windows it comes from the curated winget list
    # (Microsoft.Bicep in winget/packages.json, installed by winget/packages.ps1), which stays the
    # single install list, so this module only checks that it is on PATH. setup.sh downloads a
    # pinned copy on Linux. This is the compiler; biceptools installs the language server.
    if ($DryRun)
    {
        Write-Info '[DRY RUN] would check that bicep (Microsoft.Bicep from winget/packages.json) is on PATH'
        return
    }

    $bicep = Get-Command -Name bicep -CommandType Application -ErrorAction Ignore | Select-Object -First 1
    if (-not $bicep)
    {
        Write-Warn "bicep not found — install Microsoft.Bicep with $(Join-Path $Dotfiles 'winget\packages.ps1'), then re-run this module."
        return
    }

    $reported = (& $bicep.Source --version 2>&1 | Out-String).Trim()
    Write-Ok "Bicep CLI: $reported ($($bicep.Source))"
}

function Install-AzureCli
{
    Write-Host ''
    Write-Info '=== Azure CLI (az) ==='

    # Post-install setup for az (issue #167). az itself comes from the curated winget list
    # (Microsoft.AzureCLI in winget/packages.json), which stays the single install list. This
    # module adds the azure-devops extension, which the Azure Boards skills use, and sets
    # bicep.use_binary_from_path=true, so az deployments use the standalone bicep from the bicep
    # module instead of az's own private copy. Both settings live in the active az profile
    # ($env:AZURE_CONFIG_DIR, which `azs` switches, else ~/.azure); rerun after switching.
    $extension = 'azure-devops'

    if ($DryRun)
    {
        Write-Info "[DRY RUN] would check that az (Microsoft.AzureCLI from winget/packages.json) is on PATH, add the $extension az extension and set bicep.use_binary_from_path=true"
        return
    }

    if (-not (Get-Command -Name az -CommandType Application -ErrorAction Ignore))
    {
        Write-Warn "az not found — install Microsoft.AzureCLI with $(Join-Path $Dotfiles 'winget\packages.ps1'), then re-run this module."
        return
    }
    $azProfile = if ($env:AZURE_CONFIG_DIR) { $env:AZURE_CONFIG_DIR } else { Join-Path $HOME '.azure' }
    Write-Info "Applies to the active az profile: $azProfile"

    & az extension show --name $extension --only-show-errors *> $null
    if ($LASTEXITCODE -eq 0)
    {
        Write-Ok "az extension: $extension (already installed)"
    }
    else
    {
        & az extension add --name $extension --only-show-errors
        if ($LASTEXITCODE -eq 0)
        {
            Write-Ok "az extension: added $extension"
        }
        else
        {
            Write-Fail "az extension add --name $extension failed (exit $LASTEXITCODE)."
        }
    }

    $value = (& az config get bicep.use_binary_from_path --query value -o tsv --only-show-errors 2>$null | Out-String).Trim()
    if ($value -eq 'true')
    {
        Write-Ok 'bicep.use_binary_from_path: true (already set)'
    }
    else
    {
        & az config set bicep.use_binary_from_path=true --only-show-errors
        if ($LASTEXITCODE -eq 0)
        {
            Write-Ok 'bicep.use_binary_from_path: set to true'
        }
        else
        {
            Write-Fail "az config set bicep.use_binary_from_path=true failed (exit $LASTEXITCODE)."
        }
    }
}

function Install-AzureMcp
{
    Write-Host ''
    Write-Info '=== Azure MCP (pinned, read-only, for Claude Code) ==='

    # Replaces the Azure MCP server that the azure@claude-plugins-official plugin ran (issue #268):
    # that one floated on a weekly beta through npx, exposed every namespace, and allowed writes.
    # This pins the stable .NET global tool and starts it with --read-only, so the server itself
    # refuses writes whatever a permission rule or classifier would approve. --namespace limits
    # it to the read-mostly governance services. Keep $namespaces in step with the azure table in
    # codex/config.toml (a test compares them). Telemetry is off through the server's own env var.
    $package = 'Azure.Mcp'
    $version = '3.0.0'
    $namespaces = @('subscription', 'group', 'role', 'policy', 'monitor', 'advisor', 'pricing', 'insights')
    $serverArgs = @('server', 'start', '--read-only') + @($namespaces | ForEach-Object { '--namespace', $_ })
    $registration = "claude mcp add azure --scope user --transport stdio --env AZURE_MCP_COLLECT_TELEMETRY=false -- azmcp $($serverArgs -join ' ')"

    if ($DryRun)
    {
        Write-Info "[DRY RUN] would run: dotnet tool install --global $package --version $version"
        Write-Info "[DRY RUN] would register user-scope MCP: $registration"
        return
    }

    # Warn and skip, never fail, as in Install-BicepTools: the .NET SDK comes from the winget set.
    if (-not (Get-Command -Name dotnet -ErrorAction Ignore))
    {
        Write-Warn 'dotnet not found — install the winget module first (the .NET SDK), then re-run this module.'
        return
    }

    # Pin check via `dotnet tool list --global`, which prints the installed version.
    $installedTools = & dotnet tool list --global 2>$null | Out-String
    $installed = [regex]::Match($installedTools, '(?m)^azure\.mcp\s+(\S+)')
    if ($installed.Success -and $installed.Groups[1].Value -eq $version)
    {
        Write-Ok "Azure MCP: $package $version (already installed)"
    }
    else
    {
        if ($installed.Success)
        {
            $toolArgs = @('tool', 'update', '--global', $package, '--version', $version, '--allow-downgrade')
        }
        else
        {
            $toolArgs = @('tool', 'install', '--global', $package, '--version', $version)
        }
        & dotnet @toolArgs
        if ($LASTEXITCODE -ne 0)
        {
            Write-Fail "dotnet $($toolArgs -join ' ') failed (exit $LASTEXITCODE)."
            return
        }
        Write-Ok "Azure MCP: installed $package $version"
    }

    if (-not (Get-Command -Name claude -ErrorAction Ignore))
    {
        Write-Warn 'claude CLI not found — skipping MCP registration. Install the claude module first.'
        return
    }

    # The server name comes before --env: --env takes several values, so a name after it would be
    # read as another variable. Native command: a non-zero exit when no prior entry exists is
    # benign and does not throw.
    & claude mcp remove --scope user azure 2>$null | Out-Null
    & claude mcp add azure --scope user --transport stdio --env AZURE_MCP_COLLECT_TELEMETRY=false -- azmcp @serverArgs
    if ($LASTEXITCODE -eq 0)
    {
        Write-Ok 'Registered Azure MCP (user scope, read-only).'
        Write-Info 'It signs in through the Azure CLI (`az login`). Verify with `claude mcp get azure`.'
    }
    else
    {
        Write-Fail "claude mcp add failed (exit $LASTEXITCODE)."
    }
}

function Remove-OldBackups
{
    Write-Host ''
    Write-Info '=== Cleaning backups ==='

    if ($KeepBackups -eq 0 -and $MaxBackupAgeDays -eq 0)
    {
        Write-Warn '-KeepBackups 0 and -MaxBackupAgeDays 0 keep every real backup. Only link backups are removed.'
    }

    $docs = [Environment]::GetFolderPath('MyDocuments')
    $configBase = if ($env:XDG_CONFIG_HOME) { $env:XDG_CONFIG_HOME } else { $env:LOCALAPPDATA }

    # GetFolderPath returns '' when the Documents known folder cannot be resolved (seen on CI
    # runners with a redirected USERPROFILE), and Join-Path throws on ''.
    $docsDirs = if ($docs) { (Join-Path $docs 'PowerShell'), (Join-Path $docs 'WindowsPowerShell') } else { @() }

    $searchDirs = @($env:USERPROFILE) + $docsDirs + @(
        (Join-Path $configBase 'nvim'),
        (Join-Path $env:USERPROFILE '.claude'),
        (Join-Path $env:USERPROFILE '.codex'),
        (Join-Path $env:USERPROFILE '.codex\AGENTS.d'),
        (Join-Path $env:USERPROFILE '.pi\agent'),
        (Join-Path $env:USERPROFILE '.config\herdr'),
        (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState')
    ) | Where-Object { Test-Path $_ -PathType Container }

    # Test LinkType, never the ReparsePoint attribute: OneDrive marks its synced files and
    # folders as reparse points, and those hold real content. Directories count only as links.
    $isLink = { $_.LinkType -in 'SymbolicLink', 'Junction' }
    $allBackups = @(foreach ($dir in $searchDirs)
        {
            Get-ChildItem -Path $dir -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match '\.bak\.(\d{8}_\d{6})$' } |
                Where-Object { -not $_.PSIsContainer -or (& $isLink) }
        })

    if ($allBackups.Count -eq 0) { Write-Info 'No backup files found.'; return }

    $removed = 0
    # A backup that is a symlink or junction holds no content of its own, so it is always removed.
    $linkBackups = @($allBackups | Where-Object $isLink)
    foreach ($link in $linkBackups)
    {
        if ($DryRun)
        {
            Write-Info "[DRY RUN] would remove (link): $($link.FullName)"
        }
        else
        {
            Remove-Link $link
            Write-Ok "Removed (link): $($link.FullName)"
        }
        $removed++
    }

    $cutoff = if ($MaxBackupAgeDays -gt 0) { (Get-Date).AddDays(-$MaxBackupAgeDays) } else { $null }
    $realBackups = @($allBackups | Where-Object { -not (& $isLink) })
    $groups = $realBackups | Group-Object { $_.FullName -replace '\.bak\.\d{8}_\d{6}$', '' }

    foreach ($group in $groups)
    {
        $sorted = @($group.Group | Sort-Object Name -Descending)  # newest first

        for ($i = 0; $i -lt $sorted.Count; $i++)
        {
            $file = $sorted[$i]
            $removeByCount = $KeepBackups -gt 0 -and $i -ge $KeepBackups
            $removeByAge = $false
            if ($cutoff -and $file.Name -match '\.bak\.(\d{8}_\d{6})$')
            {
                $ts = [datetime]::ParseExact($Matches[1], 'yyyyMMdd_HHmmss', $null)
                $removeByAge = $ts -lt $cutoff
            }

            if (-not ($removeByCount -or $removeByAge)) { continue }

            $reason = if ($removeByAge) { 'age' } else { 'count' }
            if ($DryRun)
            {
                Write-Info "[DRY RUN] would remove ($reason): $($file.FullName)"
            }
            else
            {
                Remove-Item -Path $file.FullName -Force
                Write-Ok "Removed ($reason): $($file.FullName)"
            }
            $removed++
        }
    }

    if ($removed -eq 0) { Write-Info 'Nothing to prune.' }
}

# ── Main ─────────────────────────────────────────────────────────────────────

if ($Module.Count -eq 0 -and -not $CleanBackups)
{
    Write-Fail "Specify -Module <modules> and/or -CleanBackups. Run 'Get-Help .\setup.ps1' for usage."
    exit 1
}

if ($DryRun) { Write-Warn 'DRY RUN — no changes will be made.' }

foreach ($m in $Module)
{
    switch ($m)
    {
        'neovim' { Install-Neovim }
        'vim' { Install-Vim }
        'powershell' { Install-PowerShell }
        'git' { Install-Git }
        'bash' { Install-Bash }
        'tig' { Install-Tig }
        'tmux' { Install-Tmux }
        'zellij' { Install-Zellij }
        'psmux' { Install-Psmux }
        'herdr' { Install-Herdr }
        'yazi' { Install-Yazi }
        'curl' { Install-Curl }
        'winget' { Install-Winget }
        'vscode' { Install-VSCode }
        'bat' { Install-Bat }
        'claude' { Install-Claude }
        'codex' { Install-Codex }
        'pi' { Install-Pi }
        'ai-agents' { Install-AiAgents }
        'context7' { Install-Context7 }
        'fastmail' { Install-Fastmail }
        'langservers' { Install-Langservers }
        'biceptools' { Install-BicepTools }
        'bicep' { Install-Bicep }
        'azurecli' { Install-AzureCli }
        'azuremcp' { Install-AzureMcp }
        'lazygit' { Install-Lazygit }
        'windowsterminal' { Install-WindowsTerminal }
        default { Write-Warn "Unknown module '$m' — skipping." }
    }
}

if ($CleanBackups) { Remove-OldBackups }

Write-Host ''
Write-Ok 'Done.'
