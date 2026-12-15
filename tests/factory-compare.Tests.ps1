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
