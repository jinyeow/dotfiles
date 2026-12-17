#Requires -Version 7
# Helpers that the #380 scenarios share: a scratch machine on which compare.sh runs with a fake
# claude, its own tools and runs folders, and a seeded results folder, so no scenario reaches
# /home/user/eval-tools, /home/user/eval-runs or a model.

$script:CompilerPattern = '(^|-)(cc|gcc|clang|zig|tcc|c89|c99)(-[0-9.]+)?$'
$script:RequiredTools = 'git', 'jq', 'pwsh', 'node', 'nvim', 'stylua', 'shellcheck', 'bwrap', 'socat'
$script:TaskTools = 'bicep-ls', 'dotnet'

$script:FakeClaude = @'
#!/bin/bash
# A fake claude: logs each call, answers --version, and replies to the sign-in probe, a judging
# or a stage as the FAKE_CLAUDE_* variables say.
printf '%s\n' "$*" >> "$FAKE_CLAUDE_LOG"
[ "${1:-}" = --version ] && { echo "${FAKE_CLAUDE_VERSION:-2.1.345} (Claude Code)"; exit 0; }
kind=signin
for arg in "$@"; do
    case $arg in
        *judge.md*) kind=judge ;;
        /formalize-spec* | /to-change-plan* | factory-orchestrator) kind=stage ;;
    esac
done
result() { jq -cn --argjson e "$1" --arg r "$2" '{type: "result", is_error: $e, result: $r}'; }
case $kind in
    signin)
        if [ "${FAKE_CLAUDE_SIGNIN:-ok}" = auth ]; then
            result true 'Failed to authenticate. API Error: 401 {"type":"error","error":{"type":"authentication_error","message":"Invalid bearer token"}}'
            exit 1
        fi
        result false OK ;;
    judge)
        if [ "${FAKE_CLAUDE_JUDGE:-scores}" = noscores ]; then
            result false 'I could not read the candidates, so I cannot score them.'
        else
            result false '{"X": {"ac": {"AC1": {"result": "pass", "evidence": "x"}}, "escaped": 0, "false_pass": 0}, "Y": {"ac": {"AC1": {"result": "fail", "evidence": "y"}}, "escaped": 1, "false_pass": 0}, "better": "X", "why": "x"}'
        fi ;;
    stage)
        if [ "${FAKE_CLAUDE_STAGE:-ok}" = limit ]; then
            result true "You've hit your limit · resets 3pm (UTC)"
            exit 1
        fi
        result false done ;;
esac
exit 0
'@

$script:FakeSandbox = @'
#!/bin/bash
# A fake make-sandbox.sh NAME PARENT: an empty repository with one commit on main.
sb=$COMPARE_RUNS_DIR/$1
rm -rf "$sb"
git init -q -b main "$sb" && git -C "$sb" -c user.name=kit -c user.email=kit@example.invalid commit -q --allow-empty -m base
'@

function Assert-CompareSeam
{
    <#
    .SYNOPSIS
    Ends the scenario, red, when the compare.sh under test takes no COMPARE_TOOLS_DIR: run there,
    it would write to /home/user/eval-tools and /home/user/eval-runs.
    #>
    param([Parameter(Mandatory)] [string] $Repo)
    $compare = Join-Path $Repo 'evals/factory-baseline/compare.sh'
    if (-not (Select-String -LiteralPath $compare -Pattern 'COMPARE_TOOLS_DIR' -SimpleMatch -Quiet))
    {
        '== result'
        'FAIL: compare.sh has no COMPARE_TOOLS_DIR, so this scenario does not run it'
        exit 1
    }
}

function New-CompareMachine
{
    <#
    .SYNOPSIS
    Builds the scratch machine under -Out: a bin folder that holds the system commands and the
    tools compare.sh needs (a stub where one is not installed) and a fake claude, minus each name in
    -Without ('C compiler' leaves out every C compiler); a tools and a runs folder; and a results
    folder for the checkout's two commits, seeded with -Runs and -Ledger rows.
    #>
    param(
        [Parameter(Mandatory)] [string] $Repo,
        [Parameter(Mandatory)] [string] $Out,
        [string[]] $Without = @(),
        [string[]] $Runs = @(),
        [string[]] $Ledger = @()
    )
    $bin = Join-Path $Out 'bin'
    New-Item -ItemType Directory -Path $bin -Force | Out-Null
    $skip = @('claude') + $Without
    $noCompiler = $Without -contains 'C compiler'
    foreach ($dir in '/usr/local/sbin', '/usr/local/bin', '/usr/sbin', '/usr/bin', '/sbin', '/bin')
    {
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        foreach ($file in Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue)
        {
            $link = Join-Path $bin $file.Name
            if ($file.Name -in $skip -or ($noCompiler -and $file.Name -match $script:CompilerPattern) -or (Test-Path -LiteralPath $link)) { continue }
            New-Item -ItemType SymbolicLink -Path $link -Target $file.FullName | Out-Null
        }
    }
    $stubs = @($script:RequiredTools) + $script:TaskTools
    if (-not $noCompiler) { $stubs += 'cc' }
    foreach ($tool in $stubs)
    {
        $link = Join-Path $bin $tool
        if ($tool -in $Without -or (Test-Path -LiteralPath $link)) { continue }
        $real = Get-Command -Name $tool -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($real -and $real.Source -notlike "$bin*") { New-Item -ItemType SymbolicLink -Path $link -Target $real.Source | Out-Null }
        else { Set-KitScript -Path $link -Content "#!/bin/sh`nexit 0`n" }
    }
    Set-KitScript -Path (Join-Path $bin 'claude') -Content $script:FakeClaude

    $tools = Join-Path $Out 'eval-tools'
    $runsDir = Join-Path $Out 'eval-runs'
    $baseline = Join-Path $Repo 'evals/factory-baseline'
    New-Item -ItemType Directory -Path (Join-Path $tools 'verify-dotfiles') -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $baseline 'issues.tsv') -Destination $tools
    Copy-Item -LiteralPath (Join-Path $baseline 'issues') -Destination $tools -Recurse
    foreach ($name in 'make-ref.sh', 'grade.sh', 'judge-prep.sh') { Set-KitScript -Path (Join-Path $tools $name) -Content "#!/bin/bash`nexit 0`n" }
    Set-KitScript -Path (Join-Path $tools 'make-sandbox.sh') -Content $script:FakeSandbox
    Set-KitText -Path (Join-Path $tools 'judge.md') -Lines @('# stub: the fake claude answers the judge')
    Set-KitText -Path (Join-Path $tools 'verify-dotfiles/verify.ps1') -Lines @('# stub: no scenario runs a sandbox check')
    foreach ($task in '240', '177', '143', '238') { New-Item -ItemType Directory -Path (Join-Path $runsDir "grades/$task-ref") -Force | Out-Null }

    $old = "$(& git -C $Repo merge-base HEAD origin/main)"
    $new = "$(& git -C $Repo rev-parse HEAD)"
    $folder = Join-Path $baseline 'results/compare/scenario-380'
    # The folder goes before each seeding, so no earlier run's files reach this one.
    Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    Set-KitText -Path (Join-Path $folder 'arms.tsv') -Lines @("old`t$old", "new`t$new")
    Set-KitText -Path (Join-Path $folder 'runs.tsv') -Lines (@("task`tarm`trep`toutcome`tnote`tescaped`tjudge_ac_pass`tcaught`tev_real`tev_test`tev_missing`tfalse_pass`tusd`tusd_verify`tseconds`tledger`ttranscript") + $Runs)
    Set-KitText -Path (Join-Path $folder 'ledger.tsv') -Lines (@("task`tarm`trep`tstage`texit`tusd`tusd_verify`tunpriced_tokens`tseconds`ttranscript") + $Ledger)

    [pscustomobject]@{
        Compare = Join-Path $baseline 'compare.sh'
        Bin = $bin
        Tools = $tools
        Runs = $runsDir
        Folder = $folder
        Log = Join-Path $Out 'claude-calls.log'
    }
}

function Set-KitScript
{
    param([string] $Path, [string] $Content)
    [IO.File]::WriteAllText($Path, ($Content -replace "`r`n", "`n"))
    & chmod +x $Path
}

function Set-KitText
{
    param([string] $Path, [string[]] $Lines)
    [IO.File]::WriteAllText($Path, (($Lines -join "`n") + "`n"))
}

function Invoke-Compare
{
    <#
    .SYNOPSIS
    Runs compare.sh on the machine with a clean environment: its bin folder as PATH, its tools and
    runs folders, and -Env (FAKE_CLAUDE_*, COMPARE_*). Returns the exit code, the output and the
    claude calls this start made, each with its kind: version, signin, judge or stage.
    #>
    param(
        [Parameter(Mandatory)] $Machine,
        [string[]] $Arguments = @(),
        [hashtable] $Env = @{}
    )
    $before = if (Test-Path -LiteralPath $Machine.Log) { @(Get-Content -LiteralPath $Machine.Log).Count } else { 0 }
    $vars = [ordered]@{
        HOME = $env:HOME
        PATH = $Machine.Bin
        TMPDIR = [IO.Path]::GetTempPath().TrimEnd('/')
        LANG = 'C.UTF-8'
        COMPARE_TOOLS_DIR = $Machine.Tools
        COMPARE_RUNS_DIR = $Machine.Runs
        FAKE_CLAUDE_LOG = $Machine.Log
    }
    foreach ($key in $Env.Keys) { $vars[$key] = $Env[$key] }
    $assignments = @($vars.Keys | ForEach-Object { "$_=$($vars[$_])" })
    $output = & /usr/bin/env -i @assignments /bin/bash $Machine.Compare @Arguments 2>&1
    $code = $LASTEXITCODE
    $lines = if (Test-Path -LiteralPath $Machine.Log) { @(Get-Content -LiteralPath $Machine.Log) } else { @() }
    $calls = @($lines | Select-Object -Skip $before | ForEach-Object {
            $kind = if ($_ -match '^--version') { 'version' }
            elseif ($_ -match 'judge\.md') { 'judge' }
            elseif ($_ -match '(^|\s)(/formalize-spec|/to-change-plan|factory-orchestrator)') { 'stage' }
            else { 'signin' }
            [pscustomobject]@{ Kind = $kind; Line = $_ }
        })
    [pscustomobject]@{ ExitCode = $code; Output = @($output | ForEach-Object { "$_" }); Calls = $calls }
}

function Show-Compare
{
    param([string] $Title, $Result)
    "== $Title (exit $($Result.ExitCode))"
    $Result.Output
    '== claude calls'
    $Result.Calls | ForEach-Object { "[$($_.Kind)] $($_.Line)" }
}

function Get-KitHash
{
    param([string] $Path)
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}

function Write-ScenarioResult
{
    <#
    .SYNOPSIS
    Prints one FAIL line per failure, or one PASS line, and exits 0 or 1.
    #>
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Collections.Generic.List[string]] $Failures,
        [Parameter(Mandatory)] [string] $PassLine
    )
    '== result'
    $Failures | ForEach-Object { "FAIL: $_" }
    if ($Failures.Count -eq 0) { "PASS: $PassLine" }
    exit ([int]($Failures.Count -gt 0))
}
