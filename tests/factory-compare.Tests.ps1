#Requires -Version 7
# Behavioural tests for evals/factory-baseline/compare-report.sh: the report arithmetic and the
# decision rule, on the fixture comparisons under evals/factory-baseline/fixtures/compare/.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:Repo = Split-Path $PSScriptRoot -Parent
    $script:Report = Join-Path $script:Repo 'evals/factory-baseline/compare-report.sh'
    $script:Fixtures = Join-Path $script:Repo 'evals/factory-baseline/fixtures/compare'

    function Invoke-CompareReport
    {
        param(
            [Parameter(Mandatory)] [string] $Case,
            [scriptblock] $EditRuns
        )
        $dir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        Copy-Item -LiteralPath (Join-Path $script:Fixtures $Case) -Destination $dir -Recurse
        if ($EditRuns)
        {
            $runsPath = Join-Path $dir 'runs.tsv'
            $rows = @(Import-Csv -LiteralPath $runsPath -Delimiter "`t" | ForEach-Object $EditRuns)
            $rows | Export-Csv -LiteralPath $runsPath -Delimiter "`t" -UseQuotes Never
        }
        $output = & bash $script:Report $dir 2>&1
        $reportPath = Join-Path $dir 'report.md'
        [pscustomobject]@{
            ExitCode = $LASTEXITCODE
            Output = ($output -join "`n")
            Report = if (Test-Path -LiteralPath $reportPath) { Get-Content -LiteralPath $reportPath -Raw } else { '' }
        }
    }

    function Get-TaskSection
    {
        param([string] $Report, [string] $Task)
        if ($Report -match "(?s)## Task #$Task\n(.*?)(?=\n## |\z)") { return $Matches[1] }
        return ''
    }
}

Describe 'compare-report.sh' -Skip:$IsWindows {
    It 'gives the worth it verdict when the new arm escapes fewer defects on every task' {
        $r = Invoke-CompareReport -Case 'worth-it'
        $r.ExitCode | Should -Be 0 -Because $r.Output
        $r.Report | Should -Match '(?m)^Verdict: worth it$'
    }

    It 'gives the not worth it verdict when a task gets worse or a false pass appears' {
        $r = Invoke-CompareReport -Case 'not-worth-it'
        $r.Report | Should -Match '(?m)^Verdict: not worth it$'
        $r.Report | Should -Match '\(2\) .*fails.*#238'
        $r.Report | Should -Match '\(3\) .*fails.*1 false-pass'
    }

    It 'gives the inconclusive verdict when the escaped-defect ranges overlap on every task' {
        $r = Invoke-CompareReport -Case 'inconclusive'
        $r.Report | Should -Match '(?m)^Verdict: inconclusive$'
    }

    It 'reports the run count, mean, min and max of escaped defects per task and arm' {
        $section = Get-TaskSection -Report (Invoke-CompareReport -Case 'worth-it').Report -Task '240'
        $section | Should -Match ([regex]::Escape('| Escaped HIGH or MED defects | 3 | 2.00 | 1.00 | 3.00 | 3 | 0.33 | 0.00 | 1.00 |'))
    }

    It 'reports every metric the comparison names for each task' {
        $section = Get-TaskSection -Report (Invoke-CompareReport -Case 'worth-it').Report -Task '177'
        foreach ($metric in 'Escaped HIGH or MED defects', 'Judge AC passes', 'Defects caught before the PR',
            'Evidence rows: real run', 'Evidence rows: test only', 'Evidence rows: missing', 'False-pass evidence rows',
            'API-equivalent USD', 'Verification USD', 'Critical-path seconds')
        {
            $section | Should -Match ('\| ' + [regex]::Escape($metric) + ' \|')
        }
    }

    It 'gives the verification stages share of the cost' {
        $section = Get-TaskSection -Report (Invoke-CompareReport -Case 'worth-it').Report -Task '240'
        $section | Should -Match ([regex]::Escape('| Verification share of USD | 10% | 27% |'))
    }

    It 'gives the extra USD per escaped defect avoided' {
        (Invoke-CompareReport -Case 'worth-it').Report | Should -Match 'Extra USD per escaped defect avoided: 5\.00\b'
        (Invoke-CompareReport -Case 'not-worth-it').Report | Should -Match 'Extra USD per escaped defect avoided: 5\.91\b'
        (Invoke-CompareReport -Case 'inconclusive').Report | Should -Match 'Extra USD per escaped defect avoided: 23\.33\b'
    }

    It 'keeps a rail run in the cost and out of the quality metrics, and lists it' {
        $r = Invoke-CompareReport -Case 'not-worth-it'
        $section = Get-TaskSection -Report $r.Report -Task '143'
        $section | Should -Match ([regex]::Escape('| API-equivalent USD | 3 | 10.00 | 10.00 | 10.00 | 3 | 16.67 | 15.00 | 20.00 |'))
        $section | Should -Match ([regex]::Escape('| Escaped HIGH or MED defects | 3 | 0.33 | 0.00 | 1.00 | 2 | 0.00 | 0.00 | 0.00 |'))
        $r.Report | Should -Match '(?m)^- #143 new rep 3: cap$'
    }

    It 'names a missing run and why, and counts the runs it covers' {
        $r = Invoke-CompareReport -Case 'inconclusive'
        $r.Report | Should -Match 'Runs covered: 23 of 24'
        $r.Report | Should -Match '(?m)^- #177 old rep 3: sandbox setup failed$'
        $section = Get-TaskSection -Report $r.Report -Task '177'
        $section | Should -Match ([regex]::Escape('| Escaped HIGH or MED defects | 2 | 1.00 | 1.00 | 1.00 | 3 | 0.67 | 0.00 | 1.00 |'))
    }

    It 'names each planned run that has no row as not run, and counts it' {
        $r = Invoke-CompareReport -Case 'worth-it' -EditRuns { if ($_.task -ne '238' -or $_.rep -ne '3') { $_ } }
        $r.Report | Should -Match 'Runs covered: 22 of 24'
        $r.Report | Should -Match '(?m)^- #238 old rep 3: not run, runs\.tsv has no row for it$'
        $r.Report | Should -Match '(?m)^- #238 new rep 3: not run, runs\.tsv has no row for it$'
    }

    It 'lists a setup-error run as stopped by the machine and counts it in no metric' {
        $note = 'stopped by the machine in the formalize stage: usage limit or sign-in'
        $r = Invoke-CompareReport -Case 'worth-it' -EditRuns {
            if ($_.task -eq '238' -and $_.rep -eq '3')
            {
                $_.outcome = 'setup-error'; $_.note = $note
                foreach ($c in 'escaped', 'judge_ac_pass', 'caught', 'ev_real', 'ev_test', 'ev_missing', 'false_pass', 'usd', 'usd_verify', 'seconds') { $_.$c = '-' }
            }
            $_
        }
        $r.Report | Should -Match 'Runs covered: 22 of 24'
        $r.Report | Should -Match '(?m)^Stopped by the machine:$'
        $r.Report | Should -Match "(?m)^- #238 old rep 3: $([regex]::Escape($note))$"
        $r.Report | Should -Match "(?m)^- #238 new rep 3: $([regex]::Escape($note))$"
        Get-TaskSection -Report $r.Report -Task '238' | Should -Match ([regex]::Escape('| API-equivalent USD | 2 | 10.00 | 10.00 | 10.00 | 2 | 15.00 | 15.00 | 15.00 |'))
    }

    It 'fails rule (1) and gives no extra USD figure when the new arm escapes as many defects' {
        $r = Invoke-CompareReport -Case 'worth-it' -EditRuns { if ($_.outcome -eq 'shipped') { $_.escaped = '1' }; $_ }
        $r.Report | Should -Match '(?m)^\(1\) .*: fails \(old \d+, new \d+\)\.$'
        $r.Report | Should -Match 'Extra USD per escaped defect avoided: n/a, the new arm avoided no escaped defect'
    }

    It 'exits 2 and writes no report when plan.tsv is missing' {
        $dir = Join-Path $TestDrive 'no-plan'
        New-Item -ItemType Directory -Path $dir | Out-Null
        Copy-Item -LiteralPath (Join-Path $script:Fixtures 'worth-it/runs.tsv') -Destination $dir
        $output = & bash $script:Report $dir 2>&1
        $LASTEXITCODE | Should -Be 2
        ($output -join "`n") | Should -Match 'plan\.tsv'
        Test-Path -LiteralPath (Join-Path $dir 'report.md') | Should -BeFalse
    }

    It 'lists the ledger and transcript of each run' {
        (Invoke-CompareReport -Case 'worth-it').Report | Should -Match ([regex]::Escape('| #238 | new | 2 | shipped |  | ledger.tsv:238-new-2 | transcripts/238-new-2/ |'))
    }

    It 'exits 2 and writes no report when runs.tsv is missing' {
        $dir = Join-Path $TestDrive 'empty'
        New-Item -ItemType Directory -Path $dir | Out-Null
        $output = & bash $script:Report $dir 2>&1
        $LASTEXITCODE | Should -Be 2
        ($output -join "`n") | Should -Match 'runs\.tsv'
        Test-Path -LiteralPath (Join-Path $dir 'report.md') | Should -BeFalse
    }
}

Describe 'prices.jq' -Skip:$IsWindows {
    It 'prices a million of each token kind for <Model>' -TestCases @(
        @{ Model = 'claude-opus-5-5'; Usd = '29.4' }
        @{ Model = 'claude-sonnet-5-5'; Usd = '14.7' }
        @{ Model = 'claude-haiku-5-5'; Usd = '0.735' }
    ) {
        $usage = '{"input_tokens": 1000000, "cache_creation_input_tokens": 1000000, "cache_read_input_tokens": 1000000, "output_tokens": 1000000}'
        $program = "include `"prices`"; usd(price(`"$Model`"); $usage) * 1000 | round / 1000"
        $result = & jq -n -L (Join-Path $script:Repo 'evals/factory-baseline') $program
        $LASTEXITCODE | Should -Be 0
        $result | Should -Be $Usd
    }

    It 'gives no price for an unknown model' {
        & jq -n -L (Join-Path $script:Repo 'evals/factory-baseline') 'include "prices"; price("gpt-x")' | Should -Be 'null'
    }
}

Describe 'compare.sh' -Skip:$IsWindows {
    BeforeAll {
        $script:Baseline = Join-Path $script:Repo 'evals/factory-baseline'
        $script:Compare = Join-Path $script:Baseline 'compare.sh'
        if (-not (Select-String -LiteralPath $script:Compare -Pattern 'COMPARE_TOOLS_DIR' -SimpleMatch -Quiet))
        {
            throw 'compare.sh takes no COMPARE_TOOLS_DIR, so these tests do not run it: it would write to /home/user/eval-tools and /home/user/eval-runs.'
        }
        $script:Seeded = [System.Collections.Generic.List[string]]::new()

        # A fake claude: logs each call, answers --version, and replies to a sign-in probe, a
        # judging (its prompt names judge.md) or a stage as the FAKE_CLAUDE_* variables say.
        $script:FakeClaude = @'
#!/bin/bash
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
        # The build stage ships: it writes the PR body where the prompt says.
        if [[ $* =~ body\ to\ ([^[:space:]]+)\ instead ]]; then
            mkdir -p "$(dirname "${BASH_REMATCH[1]}")" && printf '## Summary\n\nDone.\n' > "${BASH_REMATCH[1]}"
        fi
        result false done ;;
esac
exit 0
'@

        # Links the system commands into BIN, except claude, the names in SKIP and, with NOCC=1,
        # every C compiler; then adds each tool compare.sh checks for, a stub where it is not installed.
        $script:MakeBin = @'
bin=$1 skip=" claude $2 " nocc=$3
# One ln for every link: an ln per command costs seconds per machine.
declare -A seen
links=()
for d in /usr/local/sbin /usr/local/bin /usr/sbin /usr/bin /sbin /bin; do
    [ -d "$d" ] || continue
    for f in "$d"/*; do
        n=${f##*/}
        [ -x "$f" ] && [ ! -d "$f" ] && [ -z "${seen[$n]}" ] || continue
        case $skip in *" $n "*) continue ;; esac
        [ "$nocc" = 1 ] && [[ $n =~ (^|-)(cc|gcc|clang|zig|tcc|c89|c99)(-[0-9.]+)?$ ]] && continue
        seen[$n]=1
        links+=("$f")
    done
done
ln -s -t "$bin" "${links[@]}"
tools="git jq pwsh node nvim stylua shellcheck bwrap socat bicep-ls dotnet"
[ "$nocc" = 1 ] || tools="$tools cc"
for n in $tools; do
    case $skip in *" $n "*) continue ;; esac
    [ -e "$bin/$n" ] && continue
    real=$(command -v "$n" 2> /dev/null)
    if [ -n "$real" ]; then ln -s "$real" "$bin/$n"; else printf '#!/bin/sh\nexit 0\n' > "$bin/$n" && chmod +x "$bin/$n"; fi
done
'@

        function Set-TestScript
        {
            param([string] $Path, [string] $Content)
            [IO.File]::WriteAllText($Path, $Content)
            & chmod +x $Path
        }

        function Set-TestLines
        {
            param([string] $Path, [string[]] $Lines)
            [IO.File]::WriteAllText($Path, (($Lines -join "`n") + "`n"))
        }

        # A scratch machine: a bin folder with the fake claude, tools and runs folders with fake
        # harness scripts, and a results folder for this checkout's two commits.
        function New-CompareMachine
        {
            param(
                [string[]] $Without = @(),
                [string[]] $Runs = @()
            )
            $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            $bin = Join-Path $root 'bin'
            $tools = Join-Path $root 'eval-tools'
            $runsDir = Join-Path $root 'eval-runs'
            New-Item -ItemType Directory -Path $bin, (Join-Path $tools 'verify-dotfiles') -Force | Out-Null
            $skip = @($Without | Where-Object { $_ -ne 'C compiler' }) -join ' '
            & bash -c $script:MakeBin make-bin $bin $skip ([int]($Without -contains 'C compiler'))
            Set-TestScript -Path (Join-Path $bin 'claude') -Content $script:FakeClaude
            Copy-Item -LiteralPath (Join-Path $script:Baseline 'issues.tsv') -Destination $tools
            Copy-Item -LiteralPath (Join-Path $script:Baseline 'issues') -Destination $tools -Recurse
            Set-TestLines -Path (Join-Path $tools 'verify-dotfiles/verify.ps1') -Lines @('# fake')
            Set-TestLines -Path (Join-Path $tools 'judge.md') -Lines @('# fake')
            foreach ($name in 'make-ref.sh', 'grade.sh') { Set-TestScript -Path (Join-Path $tools $name) -Content "#!/bin/bash`nexit 0`n" }
            Set-TestScript -Path (Join-Path $tools 'judge-prep.sh') -Content @'
#!/bin/bash
mkdir -p "$COMPARE_RUNS_DIR/judge-$1"
echo "X=$2 Y=$3" > "$COMPARE_RUNS_DIR/key-$1.txt"
'@
            Set-TestScript -Path (Join-Path $tools 'make-sandbox.sh') -Content @'
#!/bin/bash
sb=$COMPARE_RUNS_DIR/$1
rm -rf "$sb"
git init -q -b main "$sb" && git -C "$sb" -c user.name=test -c user.email=test@example.invalid commit -q --allow-empty -m base
'@
            foreach ($task in '240', '177', '143', '238') { New-Item -ItemType Directory -Path (Join-Path $runsDir "grades/$task-ref") -Force | Out-Null }

            $old = "$(& git -C $script:Repo merge-base HEAD origin/main 2> $null)"
            $new = "$(& git -C $script:Repo rev-parse HEAD)"
            $folder = Join-Path $script:Baseline "results/compare/pester-$(Split-Path $root -Leaf)"
            New-Item -ItemType Directory -Path $folder -Force | Out-Null
            $script:Seeded.Add($folder)
            Set-TestLines -Path (Join-Path $folder 'arms.tsv') -Lines @("old`t$old", "new`t$new")
            Set-TestLines -Path (Join-Path $folder 'runs.tsv') -Lines (@("task`tarm`trep`toutcome`tnote`tescaped`tjudge_ac_pass`tcaught`tev_real`tev_test`tev_missing`tfalse_pass`tusd`tusd_verify`tseconds`tledger`ttranscript") + $Runs)
            Set-TestLines -Path (Join-Path $folder 'ledger.tsv') -Lines @("task`tarm`trep`tstage`texit`tusd`tusd_verify`tunpriced_tokens`tseconds`ttranscript")
            [pscustomobject]@{ Bin = $bin; Tools = $tools; Runs = $runsDir; Folder = $folder; Log = Join-Path $root 'claude-calls.log' }
        }

        # Runs compare.sh on the machine in a clean environment. Returns the exit code, the output
        # and this start's claude calls, each with its kind: version, signin, judge or stage.
        function Invoke-Compare
        {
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
            $output = & /usr/bin/env -i @assignments /bin/bash $script:Compare @Arguments 2>&1
            $code = $LASTEXITCODE
            $lines = if (Test-Path -LiteralPath $Machine.Log) { @(Get-Content -LiteralPath $Machine.Log) } else { @() }
            $calls = @($lines | Select-Object -Skip $before | ForEach-Object {
                    if ($_ -match '^--version') { 'version' }
                    elseif ($_ -match 'judge\.md') { 'judge' }
                    elseif ($_ -match '(^|\s)(/formalize-spec|/to-change-plan|factory-orchestrator)') { 'stage' }
                    else { 'signin' }
                })
            [pscustomobject]@{ ExitCode = $code; Output = (@($output | ForEach-Object { "$_" }) -join "`n"); Calls = $calls }
        }

        function Get-Rows
        {
            param($Machine, [string] $File = 'runs.tsv')
            @(Import-Csv -LiteralPath (Join-Path $Machine.Folder $File) -Delimiter "`t")
        }
    }

    # compare.sh picks the last results folder whose arms.tsv names its commits, so each test's
    # folder goes before the next test seeds its own.
    AfterEach {
        foreach ($folder in $script:Seeded) { Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue }
        $script:Seeded.Clear()
    }

    It 'stops at the cost cap before any stage, in the folders that COMPARE_TOOLS_DIR and COMPARE_RUNS_DIR name' {
        $m = New-CompareMachine
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_CAP_USD = '0' }
        $r.ExitCode | Should -Be 0 -Because $r.Output
        $r.Output | Should -Match 'Stopped: the ledger is at \$0\.00, past the \$0 cap'
        $r.Calls | Where-Object { $_ -eq 'stage' } | Should -BeNullOrEmpty
        Get-Rows -Machine $m | Should -BeNullOrEmpty
    }

    It 'stops in the preflight with exit 4 and names the C compiler when the machine has none' {
        $m = New-CompareMachine -Without 'C compiler'
        $runsHash = (Get-FileHash -LiteralPath (Join-Path $m.Folder 'runs.tsv')).Hash
        $ledgerHash = (Get-FileHash -LiteralPath (Join-Path $m.Folder 'ledger.tsv')).Hash
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1'
        $r.ExitCode | Should -Be 4 -Because $r.Output
        $r.Output | Should -Match 'Preflight failed: tools: .*C compiler'
        $r.Calls | Where-Object { $_ -ne 'version' } | Should -BeNullOrEmpty
        (Get-FileHash -LiteralPath (Join-Path $m.Folder 'runs.tsv')).Hash | Should -Be $runsHash
        (Get-FileHash -LiteralPath (Join-Path $m.Folder 'ledger.tsv')).Hash | Should -Be $ledgerHash
        Test-Path -LiteralPath (Join-Path $m.Folder 'plan.tsv') | Should -BeFalse
    }

    It 'names every missing tool at once' {
        $m = New-CompareMachine -Without 'stylua', 'socat'
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1'
        $r.ExitCode | Should -Be 4 -Because $r.Output
        $r.Output | Should -Match 'Preflight failed: tools: .*stylua.*socat'
    }

    It 'stops in the preflight when the tools folder has no harness from setup.sh' {
        $m = New-CompareMachine
        Remove-Item -LiteralPath (Join-Path $m.Tools 'verify-dotfiles') -Recurse
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1'
        $r.ExitCode | Should -Be 4 -Because $r.Output
        $r.Output | Should -Match 'Preflight failed: tools: .*setup\.sh'
    }

    It 'stops in the preflight and names each missing harness file when setup.sh did not finish' {
        $m = New-CompareMachine
        Remove-Item -LiteralPath (Join-Path $m.Tools 'judge.md'), (Join-Path $m.Tools 'grade.sh')
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1'
        $r.ExitCode | Should -Be 4 -Because $r.Output
        $r.Output | Should -Match 'Preflight failed: tools: .*grade\.sh, judge\.md.*setup\.sh'
        $r.Calls | Should -BeNullOrEmpty
    }

    It 'stops in the preflight and names the task and the tool when a planned task needs a missing tool' {
        $m = New-CompareMachine -Without 'bicep-ls', 'dotnet'
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1'
        $r.ExitCode | Should -Be 4 -Because $r.Output
        $r.Output | Should -Match 'Preflight failed: task: #143 needs bicep-ls, dotnet'
        $r.Output | Should -Match 'COMPARE_TASKS'
        $r.Calls | Where-Object { $_ -ne 'version' } | Should -BeNullOrEmpty
    }

    It 'plans only the tasks COMPARE_TASKS names, so a task left out needs none of its tools' {
        $m = New-CompareMachine -Without 'bicep-ls', 'dotnet'
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_TASKS = '238 240'; COMPARE_CAP_USD = '0' }
        $r.ExitCode | Should -Be 0 -Because $r.Output
        @(Get-Rows -Machine $m -File 'plan.tsv' | Select-Object -ExpandProperty task -Unique) -join ' ' | Should -Be '238 240'
    }

    It 'exits 2 and names a task in COMPARE_TASKS that compare.sh does not know' {
        $m = New-CompareMachine
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_TASKS = '238 999' }
        $r.ExitCode | Should -Be 2 -Because $r.Output
        $r.Output | Should -Match '999'
        $r.Calls | Where-Object { $_ -ne 'version' } | Should -BeNullOrEmpty
    }

    It 'records the claude version in a new results folder and stops a later start on another version' {
        $m = New-CompareMachine
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_CAP_USD = '0'; FAKE_CLAUDE_VERSION = '2.1.345' }
        $r.ExitCode | Should -Be 0 -Because $r.Output
        Get-Content -LiteralPath (Join-Path $m.Folder 'claude-version.txt') | Should -Be '2.1.345 (Claude Code)'
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_CAP_USD = '0'; FAKE_CLAUDE_VERSION = '2.1.345' }
        $r.ExitCode | Should -Be 0 -Because $r.Output
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_CAP_USD = '0'; FAKE_CLAUDE_VERSION = '2.1.347' }
        $r.ExitCode | Should -Be 4 -Because $r.Output
        $r.Output | Should -Match 'Preflight failed: claude version: .*2\.1\.347.*2\.1\.345'
        $r.Calls | Where-Object { $_ -ne 'version' } | Should -BeNullOrEmpty
    }

    It 'stops in the preflight and names the sign-in check when the sign-in probe fails' {
        $m = New-CompareMachine
        $ledgerHash = (Get-FileHash -LiteralPath (Join-Path $m.Folder 'ledger.tsv')).Hash
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ FAKE_CLAUDE_SIGNIN = 'auth' }
        $r.ExitCode | Should -Be 4 -Because $r.Output
        $r.Output | Should -Match 'Preflight failed: sign-in: Failed to authenticate'
        @($r.Calls | Where-Object { $_ -eq 'signin' }).Count | Should -Be 1
        $r.Calls | Where-Object { $_ -in 'judge', 'stage' } | Should -BeNullOrEmpty
        (Get-FileHash -LiteralPath (Join-Path $m.Folder 'ledger.tsv')).Hash | Should -Be $ledgerHash
        Test-Path -LiteralPath (Join-Path $m.Folder 'preflight') | Should -BeFalse
    }

    It 'checks the sign-in on every start and on --rejudge, and keeps the probe transcript' {
        $m = New-CompareMachine
        foreach ($arguments in @('--reps', '1'), @('--reps', '1'), @('--rejudge'))
        {
            $r = Invoke-Compare -Machine $m -Arguments $arguments -Env @{ COMPARE_CAP_USD = '0' }
            $r.ExitCode | Should -Be 0 -Because $r.Output
            @($r.Calls | Where-Object { $_ -eq 'signin' }).Count | Should -Be 1 -Because "compare.sh $arguments"
        }
        Test-Path -LiteralPath (Join-Path $m.Folder 'preflight/sign-in.jsonl') | Should -BeTrue
    }

    It 'keeps the runs an earlier start planned when a rerun names fewer tasks' {
        $m = New-CompareMachine
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_CAP_USD = '0' }
        $r.ExitCode | Should -Be 0 -Because $r.Output
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_CAP_USD = '0'; COMPARE_TASKS = '177' }
        $r.ExitCode | Should -Be 0 -Because $r.Output
        $plan = Get-Rows -Machine $m -File 'plan.tsv'
        $plan.Count | Should -Be 8
        @($plan | Where-Object task -EQ '238').Count | Should -Be 2
    }

    It 'judges again only the tasks of the unscored pairs, and keeps plan.tsv as it is' {
        $note = "missing`tthe judge reply has no escaped, ac and false_pass scores for X" + ("`t-" * 10)
        $m = New-CompareMachine -Without 'bicep-ls', 'dotnet' -Runs @(
            "238`told`t1`t$note`tledger.tsv:238-old-1`ttranscripts/238-old-1/"
            "238`tnew`t1`t$note`tledger.tsv:238-new-1`ttranscripts/238-new-1/"
        )
        $planPath = Join-Path $m.Folder 'plan.tsv'
        Set-TestLines -Path $planPath -Lines @("task`tarm`trep", "238`told`t1", "238`tnew`t1")
        $before = (Get-FileHash -LiteralPath $planPath).Hash
        $r = Invoke-Compare -Machine $m -Arguments '--rejudge'
        $r.ExitCode | Should -Be 0 -Because $r.Output
        $r.Output | Should -Match 'Judged again: 1 pairs'
        (Get-FileHash -LiteralPath $planPath).Hash | Should -Be $before
    }

    It 'judges a finished pair and records the scores of each arm from the judge reply' {
        $m = New-CompareMachine
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_TASKS = '238' }
        $r.ExitCode | Should -Be 0 -Because $r.Output
        $rows = Get-Rows -Machine $m
        ($rows | Where-Object arm -EQ 'old').outcome | Should -Be 'shipped' -Because $r.Output
        ($rows | Where-Object arm -EQ 'old').escaped | Should -Be '0'
        ($rows | Where-Object arm -EQ 'new').escaped | Should -Be '1'
    }

    It 'stops in the preflight and names the judge check when the judge reply on the fixture pair has no scores' {
        $m = New-CompareMachine
        $ledgerHash = (Get-FileHash -LiteralPath (Join-Path $m.Folder 'ledger.tsv')).Hash
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ FAKE_CLAUDE_JUDGE = 'noscores' }
        $r.ExitCode | Should -Be 4 -Because $r.Output
        $r.Output | Should -Match 'Preflight failed: judge: '
        @($r.Calls | Where-Object { $_ -eq 'judge' }).Count | Should -Be 1
        $r.Calls | Where-Object { $_ -eq 'stage' } | Should -BeNullOrEmpty
        (Get-FileHash -LiteralPath (Join-Path $m.Folder 'ledger.tsv')).Hash | Should -Be $ledgerHash
    }

    It 'checks the judge on the first start of a results folder and on --rejudge only' {
        $m = New-CompareMachine
        foreach ($start in @{ Arguments = @('--reps', '1'); Judge = 1 }, @{ Arguments = @('--reps', '1'); Judge = 0 }, @{ Arguments = @('--rejudge'); Judge = 1 })
        {
            $r = Invoke-Compare -Machine $m -Arguments $start.Arguments -Env @{ COMPARE_CAP_USD = '0' }
            $r.ExitCode | Should -Be 0 -Because $r.Output
            @($r.Calls | Where-Object { $_ -eq 'judge' }).Count | Should -Be $start.Judge -Because "compare.sh $($start.Arguments)"
        }
        Test-Path -LiteralPath (Join-Path $m.Folder 'judge-check.txt') | Should -BeTrue
    }

    It 'exits 3 after the first stage that ends on the usage limit, with a setup-error row for each arm' {
        $m = New-CompareMachine
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ FAKE_CLAUDE_STAGE = 'limit' }
        $r.ExitCode | Should -Be 3 -Because $r.Output
        $r.Output | Should -Match 'Stopped: Claude Code hit its usage limit or could not sign in'
        Test-Path -LiteralPath (Join-Path $m.Runs '240-old1/.git') | Should -BeTrue
        @($r.Calls | Where-Object { $_ -eq 'stage' }).Count | Should -Be 1
        $rows = Get-Rows $m
        $rows.arm | Should -Be 'old', 'new'
        foreach ($row in $rows)
        {
            $row.task | Should -Be '240'
            $row.outcome | Should -Be 'setup-error'
            $row.note | Should -Be 'stopped by the machine in the formalize stage: usage limit or sign-in'
            $row.usd | Should -Be '-'
        }
    }

    It 'plans a pair with setup-error rows again on the next start' {
        $note = "setup-error`tstopped by the machine in the plan stage: usage limit or sign-in" + ("`t-" * 10)
        $m = New-CompareMachine -Runs @(
            "240`told`t1`t$note`tledger.tsv:240-old-1`ttranscripts/240-old-1/"
            "240`tnew`t1`t$note`tledger.tsv:240-new-1`ttranscripts/240-new-1/"
        )
        $r = Invoke-Compare -Machine $m -Arguments '--reps', '1' -Env @{ COMPARE_TASKS = '240'; COMPARE_CAP_USD = '0' }
        $r.ExitCode | Should -Be 0 -Because $r.Output
        $r.Output | Should -Match 'Stopped: the ledger is at'
        Get-Rows $m | Should -BeNullOrEmpty
    }
}
