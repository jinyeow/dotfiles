#Requires -Version 7
<#
.SYNOPSIS
Runs this repository's CI checks locally, one check or all of them.

.DESCRIPTION
Each check mirrors a Linux job in .github/workflows/ci.yml, so a pass here predicts a pass
there. Windows-only Pester suites self-skip on Linux and run only in CI's Windows shards.

Checks:
  doctor      Lists the tools each check needs, with versions, and how to install a missing one.
  pester      Pester suites: every test file, in parallel, or the files given with -Path.
  nvim        Neovim minimal-profile headless startup smoke.
  stylua      stylua --check nvim/.
  shellcheck  shellcheck over the file list in ci.yml's shellcheck job.
  yamllint    yamllint over the tracked YAML files, with the repo's .yamllint.yml.
  pssa        PSScriptAnalyzer over the tree with the repo settings, vendored psmux/plugins excluded.
  setup-sh    setup.sh -m all --dry-run and --clean-backups smokes in a scratch HOME.
  all         Every check above except doctor.
  scenarios   The Scenario runner: runs the frozen scenarios of spec -Spec, from
              scenarios/<id>-<slug>/ in this checkout, each in a fresh detached worktree of
              -Commit, and prints one Evidence row per scenario. Not part of all: a scenario that drives
              an agent needs a signed-in claude CLI and costs a model run.

Child processes run with TERM removed, as on CI runners: with TERM=linux and no terminal,
pwsh reports a console width of -1 and Format-Table output comes back empty. Tools in
/opt/factory-tools/bin (the cloud environment's git and stylua) go first on PATH when that
folder exists. When HOME sits directly under the filesystem root (/root), Pester runs with
a scratch HOME in ~/.cache, because Split-Path returns an empty parent for /root and a
HOME inside the temp folder trips the TestSafety guard tests.

Exit codes: 0 every check passed; 1 a check failed; 2 a tool is missing (doctor says how to
install it).

.PARAMETER Check
The check to run. Defaults to all.

.PARAMETER Path
For pester: test files to run in place of the two shards, relative to the repo root. A
comma-separated list also works, as `pwsh -File` passes it as one string.

.PARAMETER Spec
For scenarios: the spec's <id>-<slug>, the name of its folder in scenarios/.

.PARAMETER Commit
For scenarios: the commit to run the scenarios against.

.PARAMETER Json
Write one JSON object with a result per check, in place of the text summary.

.EXAMPLE
pwsh .agents/skills/verify-dotfiles/verify.ps1 doctor

.EXAMPLE
pwsh .agents/skills/verify-dotfiles/verify.ps1 pester -Path tests/Set-Prompt.Tests.ps1 -Json

.EXAMPLE
pwsh .agents/skills/verify-dotfiles/verify.ps1 scenarios -Spec 358-verify-by-real-run -Commit HEAD
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('doctor', 'pester', 'nvim', 'stylua', 'shellcheck', 'yamllint', 'pssa', 'setup-sh', 'all', 'scenarios')]
    [string] $Check = 'all',

    [string] $Spec,

    [string] $Commit,

    [string[]] $Path,

    [switch] $Json
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$logDir = Join-Path ([IO.Path]::GetTempPath()) ("verify-dotfiles-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $logDir | Out-Null

$toolsBin = '/opt/factory-tools/bin'
if (Test-Path -LiteralPath $toolsBin)
{
    $env:PATH = "$toolsBin$([IO.Path]::PathSeparator)$env:PATH"
}
$env:TERM = $null

$tools = [ordered]@{
    pwsh = @{ Version = { $PSVersionTable.PSVersion.ToString() }; Install = 'packages.microsoft.com apt repo: apt-get install powershell' }
    pester = @{ Version = { (Get-Module -ListAvailable Pester | Sort-Object Version -Descending | Select-Object -First 1).Version }; Need = '5.5.0'; Install = 'Install-Module Pester -MinimumVersion 5.5.0 -Scope AllUsers' }
    pssa = @{ Version = { (Get-Module -ListAvailable PSScriptAnalyzer | Sort-Object Version -Descending | Select-Object -First 1).Version }; Install = 'Install-Module PSScriptAnalyzer -RequiredVersion 1.25.0 -Scope AllUsers' }
    git = @{ Version = { if (Get-Command git -ErrorAction SilentlyContinue) { ((& git --version) -replace '^git version\s*', '') -replace '^(\d+\.\d+\.\d+).*', '$1' } }; Need = '2.54'; Install = 'git 2.54 or later (conda-forge git into /opt/factory-tools); older git skips the config-hook suites' }
    nvim = @{ Version = { if (Get-Command nvim -ErrorAction SilentlyContinue) { ((& nvim --version) | Select-Object -First 1) -replace '^NVIM v', '' } }; Need = '0.12'; Install = 'Neovim 0.12.6, the version CI pins (the cloud environment builds it from source into /opt/nvim)' }
    stylua = @{ Version = { if (Get-Command stylua -ErrorAction SilentlyContinue) { (& stylua --version) -replace '^stylua ', '' } }; Install = 'stylua 2.5.2, the version CI pins (conda-forge or cargo install stylua --version 2.5.2)' }
    shellcheck = @{ Version = { if (Get-Command shellcheck -ErrorAction SilentlyContinue) { ((& shellcheck --version) | Select-String '^version:') -replace '^version:\s*', '' } }; Install = 'apt-get install shellcheck' }
    yamllint = @{ Version = { if (Get-Command yamllint -ErrorAction SilentlyContinue) { (& yamllint --version) -replace '^yamllint ', '' } }; Install = 'yamllint 1.38.0, the version CI pins (pipx install yamllint==1.38.0 or uv tool install yamllint==1.38.0)' }
    claude = @{ Version = { if (Get-Command claude -ErrorAction SilentlyContinue) { ((& claude --version) -split ' ')[0] } }; Install = 'Claude Code CLI (npm install -g @anthropic-ai/claude-code), signed in' }
}

function Get-ToolStatus([string] $Name)
{
    $tool = $tools[$Name]
    $version = & $tool.Version
    $ok = [bool]$version
    if ($ok -and $tool.Need)
    {
        $ok = [version]($version -replace '^(\d+\.\d+(\.\d+)?).*', '$1') -ge [version]$tool.Need
    }
    [pscustomobject]@{ Tool = $Name; Version = "$version"; Ok = $ok; Install = $tool.Install }
}

function Invoke-Logged([string] $Name, [scriptblock] $Body)
{
    $log = Join-Path $logDir "$Name.log"
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $global:LASTEXITCODE = 0
    $detail = ''
    try
    {
        $detail = (& $Body *>&1 | Tee-Object -FilePath $log | Out-String) -split "`n" | Where-Object { $_.Trim() } | Select-Object -Last 3 | Out-String
        $status = if ($LASTEXITCODE -eq 0) { 'pass' } else { 'fail' }
    }
    catch
    {
        "$_" | Add-Content -LiteralPath $log
        $detail = "$_"
        $status = 'fail'
    }
    [pscustomobject]@{
        Check = $Name
        Status = $status
        Seconds = [math]::Round($watch.Elapsed.TotalSeconds, 1)
        Detail = ($detail -replace '\x1b\[[0-9;]*m', '').Trim()
        Log = $log
    }
}

function Test-Needs([string] $Name, [string[]] $Needed)
{
    $missing = $Needed | ForEach-Object { Get-ToolStatus $_ } | Where-Object { -not $_.Ok }
    if (-not $missing) { return $null }
    [pscustomobject]@{
        Check = $Name
        Status = 'missing'
        Seconds = 0
        Detail = ($missing | ForEach-Object { "$($_.Tool) $(if ($_.Version) { $_.Version } else { 'not found' }): install $($_.Install)" }) -join '; '
        Log = $null
    }
}

$runners = [ordered]@{
    pester = @{
        Needs = @('pester', 'git')
        Body = {
            $homeParent = Split-Path $HOME -Parent
            $childHome = $HOME
            if (-not $homeParent)
            {
                $childHome = Join-Path $HOME '.cache/verify-dotfiles-home'
                New-Item -ItemType Directory -Path $childHome -Force | Out-Null
            }
            $failed = 0
            $savedHome = $env:HOME
            $env:HOME = $childHome
            try
            {
                if ($Path)
                {
                    $files = ($Path -split "," | Where-Object { $_ } | ForEach-Object { "'" + ((Join-Path $repo $_) -replace "'", "''") + "'" }) -join ','
                    & pwsh -NoProfile -Command "`$c = New-PesterConfiguration; `$c.Run.Path = @($files); `$c.Run.Exit = `$true; `$c.Output.Verbosity = 'Detailed'; Invoke-Pester -Configuration `$c"
                    if ($LASTEXITCODE -ne 0) { $failed++ }
                }
                else
                {
                    # One pwsh per test file, largest first, so the slow files start early.
                    $workers = [Environment]::ProcessorCount
                    $pesterLogs = Join-Path $logDir 'pester'
                    New-Item -ItemType Directory -Path $pesterLogs -Force | Out-Null
                    $files = Get-ChildItem -LiteralPath (Join-Path $repo 'tests') -Filter '*.Tests.ps1' -File | Sort-Object Length -Descending
                    $results = $files | ForEach-Object -ThrottleLimit $workers -Parallel {
                        $log = Join-Path $using:pesterLogs "$($_.BaseName).log"
                        $file = $_.FullName -replace "'", "''"
                        & pwsh -NoProfile -Command "`$c = New-PesterConfiguration; `$c.Run.Path = '$file'; `$c.Run.Exit = `$true; `$c.Output.Verbosity = 'Normal'; Invoke-Pester -Configuration `$c" *> $log
                        [pscustomobject]@{ Name = $_.Name; ExitCode = $LASTEXITCODE; Log = $log }
                    }
                    foreach ($result in @($results | Where-Object ExitCode -NE 0))
                    {
                        "== $($result.Name) failed (exit $($result.ExitCode))"
                        Get-Content -LiteralPath $result.Log
                        $failed++
                    }
                    "$($files.Count - $failed) of $($files.Count) test files passed, $workers at a time."
                }
            }
            finally
            {
                $env:HOME = $savedHome
            }
            $global:LASTEXITCODE = $failed
        }
    }
    nvim = @{
        Needs = @('nvim')
        Body = {
            $scratch = Join-Path $logDir 'nvim'
            foreach ($dir in 'config', 'data', 'state', 'cache')
            {
                New-Item -ItemType Directory -Path (Join-Path $scratch $dir) -Force | Out-Null
            }
            New-Item -ItemType SymbolicLink -Path (Join-Path $scratch 'config/nvim') -Target (Join-Path $repo 'nvim') | Out-Null
            $env:NVIM_PROFILE = 'minimal'
            $env:XDG_CONFIG_HOME = Join-Path $scratch 'config'
            $env:XDG_DATA_HOME = Join-Path $scratch 'data'
            $env:XDG_STATE_HOME = Join-Path $scratch 'state'
            $env:XDG_CACHE_HOME = Join-Path $scratch 'cache'
            try
            {
                & nvim --headless -c 'if v:errmsg != "" | echoerr v:errmsg | cquit 1 | endif' -c 'qa'
            }
            finally
            {
                'NVIM_PROFILE', 'XDG_CONFIG_HOME', 'XDG_DATA_HOME', 'XDG_STATE_HOME', 'XDG_CACHE_HOME' |
                    ForEach-Object { Remove-Item -LiteralPath "env:$_" -ErrorAction SilentlyContinue }
            }
        }
    }
    stylua = @{
        Needs = @('stylua')
        Body = { & stylua --check (Join-Path $repo 'nvim') }
    }
    shellcheck = @{
        Needs = @('shellcheck')
        Body = {
            # The file list lives in ci.yml only: read it from there so the two cannot drift.
            $lines = Get-Content -LiteralPath (Join-Path $repo '.github/workflows/ci.yml')
            $start = ($lines | Select-String -Pattern '^\s+shellcheck \\$' | Select-Object -First 1).LineNumber
            if (-not $start) { throw "ci.yml has no 'shellcheck \' run block; update verify.ps1 to match the shellcheck job." }
            $files = foreach ($line in $lines[$start..($lines.Count - 1)])
            {
                $file = $line.Trim() -replace '\s*\\$', ''
                if ($file) { $file }
                if ($line -notmatch '\\$') { break }
            }
            Push-Location $repo
            try { & shellcheck @files } finally { Pop-Location }
        }
    }
    yamllint = @{
        Needs = @('yamllint')
        Body = {
            Push-Location $repo
            try { & yamllint --strict -- @((& git ls-files -z '*.yml' '*.yaml') -split "`0" | Where-Object { $_ }) } finally { Pop-Location }
        }
    }
    pssa = @{
        Needs = @('pssa')
        Body = {
            $results = Invoke-ScriptAnalyzer -Path $repo -Recurse -Settings (Join-Path $repo 'PSScriptAnalyzerSettings.psd1')
            $gated = @($results | Where-Object { $_.ScriptPath -notmatch '[\\/]psmux[\\/]plugins[\\/]' })
            $gated | Format-Table RuleName, Severity, ScriptName, Line, Message -AutoSize | Out-String -Width 200
            "PSScriptAnalyzer: $(@($results).Count) result(s), $($gated.Count) gated."
            $global:LASTEXITCODE = [int]($gated.Count -gt 0)
        }
    }
    'setup-sh' = @{
        Needs = @()
        Body = {
            $failed = 0
            $scratchHome = Join-Path $logDir 'setup-home'
            New-Item -ItemType Directory -Path $scratchHome | Out-Null
            & env "HOME=$scratchHome" "XDG_CONFIG_HOME=$scratchHome/.config" bash (Join-Path $repo 'setup.sh') -m all --dry-run
            if ($LASTEXITCODE -ne 0) { "setup.sh -m all --dry-run exited $LASTEXITCODE"; $failed++ }

            $backupHome = Join-Path $logDir 'backup-home'
            New-Item -ItemType Directory -Path $backupHome | Out-Null
            $older = Join-Path $backupHome '.gitconfig.bak.20200101_010101'
            $newer = Join-Path $backupHome '.gitconfig.bak.20200101_020202'
            New-Item -ItemType File -Path $older | Out-Null
            (Get-Item -LiteralPath $older -Force).LastWriteTime = (Get-Date).AddSeconds(-5)
            New-Item -ItemType File -Path $newer | Out-Null
            $out = & env "HOME=$backupHome" bash (Join-Path $repo 'setup.sh') --clean-backups --keep-backups 1 | Out-String
            $out
            if ($out -notmatch 'Removed \(count\)') { 'expected --clean-backups to report a removed backup'; $failed++ }
            if (Test-Path -LiteralPath $older) { 'the older backup should have been removed'; $failed++ }
            if (-not (Test-Path -LiteralPath $newer)) { 'the newer backup should have survived'; $failed++ }
            $global:LASTEXITCODE = $failed
        }
    }
}

function Invoke-ScenarioRunner
{
    $folder = Join-Path $PSScriptRoot "scenarios/$Spec"
    $frozen = Join-Path $folder 'frozen.sha256'
    if (-not $Spec -or -not (Test-Path -LiteralPath $frozen))
    {
        [Console]::Error.WriteLine("No frozen scenarios for spec '$Spec': $frozen does not exist.")
        return
    }
    $sha = "$(& git -C $repo rev-parse --verify --quiet "$Commit^{commit}")"
    if (-not $sha)
    {
        [Console]::Error.WriteLine("'$Commit' is not a commit in $repo.")
        return
    }

    $recorded = @{}
    foreach ($line in Get-Content -LiteralPath $frozen)
    {
        if ($line -match '^([0-9a-f]{64})  (.+)$') { $recorded[$Matches[2]] = $Matches[1] }
    }
    $files = @(Get-ChildItem -LiteralPath $folder -File -Recurse -Force |
            ForEach-Object { [pscustomobject]@{ File = $_; Name = [IO.Path]::GetRelativePath($folder, $_.FullName).Replace('\', '/') } } |
            Where-Object Name -NE 'frozen.sha256')
    $changed = @(foreach ($file in $files)
        {
            if ($recorded[$file.Name] -ne (Get-FileHash -LiteralPath $file.File.FullName -Algorithm SHA256).Hash.ToLowerInvariant()) { $file.Name }
        }) + @($recorded.Keys | Where-Object { $_ -notin $files.Name } | ForEach-Object { "$_ (missing)" })
    if ($changed)
    {
        [Console]::Error.WriteLine("Scenarios changed after they were frozen, so no row is printed: $($changed -join ', '). A scenario changes only through its spec, with a new hash.")
        return
    }

    $rows = [System.Collections.Generic.List[string]]::new()
    $saved = @{}
    $scripts = $files | Where-Object Name -Match '^AC(\d+)-[^/]+\.ps1$' | Sort-Object { [int]($_.Name -replace '^AC(\d+)-.*', '$1') }, Name | ForEach-Object File
    foreach ($scenario in $scripts)
    {
        $name = $scenario.BaseName
        $scratch = Join-Path $logDir $name
        $worktree = Join-Path $scratch 'worktree'
        & git -C $repo worktree add --quiet --detach $worktree $sha
        if ($LASTEXITCODE -ne 0) { throw "git worktree add for $sha failed in $repo." }
        try
        {
            $isolated = @{ HOME = Join-Path $scratch 'home'; USERPROFILE = Join-Path $scratch 'home'; TMPDIR = Join-Path $scratch 'tmp'; TMP = Join-Path $scratch 'tmp'; TEMP = Join-Path $scratch 'tmp' }
            New-Item -ItemType Directory -Path $isolated.HOME, $isolated.TMPDIR, (Join-Path $scratch 'out') -Force | Out-Null
            foreach ($key in $isolated.Keys)
            {
                $saved[$key] = [Environment]::GetEnvironmentVariable($key)
                [Environment]::SetEnvironmentVariable($key, $isolated[$key])
            }
            try
            {
                $output = @(& pwsh -NoProfile -File $scenario.FullName -Repo $worktree -Out (Join-Path $scratch 'out') 2>&1 | ForEach-Object { "$_" })
                $exitCode = $LASTEXITCODE
            }
            finally
            {
                foreach ($key in $saved.Keys) { [Environment]::SetEnvironmentVariable($key, $saved[$key]) }
            }
            "== $name"
            $output

            $header = Get-Content -LiteralPath $scenario.FullName -TotalCount 1
            $result = 'FAIL'
            if ($exitCode -eq 0) { $result = 'PASS' }
            elseif ($header -match '^# Base: red "(.+)"\s*$')
            {
                $signature = $Matches[1]
                if ($output | Where-Object { $_ -match $signature }) { $result = 'RED' }
            }
            $key = "$($output | Where-Object { $_.Trim() } | Select-Object -Last 1)".Trim() -replace '\|', '\|'
            $rows.Add("| $name | $($sha.Substring(0, 7)) | $exitCode | $key | $result |")
        }
        finally
        {
            & git -C $repo worktree remove --force $worktree
        }
    }

    ''
    '| Scenario | Commit | Exit | Key output | Result |'
    '|---|---|---|---|---|'
    $rows
    $script:ScenarioExitCode = [int]($rows.Count -eq 0 -or [bool]($rows | Where-Object { $_ -notmatch '\| PASS \|$' }))
}

if ($Check -eq 'doctor')
{
    $status = $tools.Keys | ForEach-Object { Get-ToolStatus $_ }
    if ($Json) { $status | ConvertTo-Json -Depth 3 }
    else { $status | Format-Table Tool, Version, Ok, Install -AutoSize | Out-String -Width 200 }
    exit ([int](@($status | Where-Object { -not $_.Ok }).Count -gt 0) * 2)
}

if ($Check -eq 'scenarios')
{
    $script:ScenarioExitCode = 1
    Invoke-ScenarioRunner
    exit $script:ScenarioExitCode
}

$selected = if ($Check -eq 'all') { $runners.Keys } else { @($Check) }
$results = foreach ($name in $selected)
{
    $runner = $runners[$name]
    $missing = Test-Needs $name $runner.Needs
    if ($missing) { $missing } else { Invoke-Logged $name $runner.Body }
}

$exitCode = 0
if ($results.Status -contains 'missing') { $exitCode = 2 }
if ($results.Status -contains 'fail') { $exitCode = 1 }

if ($Json)
{
    [pscustomobject]@{ Repo = $repo; Commit = (& git -C $repo rev-parse --short HEAD); ExitCode = $exitCode; Results = @($results) } |
        ConvertTo-Json -Depth 4
}
else
{
    foreach ($result in $results)
    {
        "{0,-10} {1,-7} {2,6}s  {3}" -f $result.Check, $result.Status, $result.Seconds, $(if ($result.Status -ne 'pass') { $result.Detail } else { '' })
        if ($result.Status -eq 'fail') { "           log: $($result.Log)" }
    }
}
exit $exitCode
