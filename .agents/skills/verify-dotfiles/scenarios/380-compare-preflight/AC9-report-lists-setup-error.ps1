# Base: red "FAIL: the report has no list of runs stopped by the machine"
#Requires -Version 7
<#
.SYNOPSIS
AC9: compare-report.sh lists each setup-error run under "Stopped by the machine" with its note, and
counts it in no metric: not in the runs covered, the quality metrics or the cost.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Repo,
    [Parameter(Mandatory)] [string] $Out
)
$ErrorActionPreference = 'Stop'
$failures = [System.Collections.Generic.List[string]]::new()
$folder = Join-Path $Out 'results'
Copy-Item -LiteralPath (Join-Path $Repo 'evals/factory-baseline/fixtures/compare/worth-it') -Destination $folder -Recurse
$note = 'stopped by the machine in the formalize stage: usage limit or sign-in'
$lines = Get-Content -LiteralPath (Join-Path $folder 'runs.tsv') | ForEach-Object {
    if ($_ -match "^238`t(old|new)`t3`t")
    {
        "238`t$($Matches[1])`t3`tsetup-error`t$note`t-`t-`t-`t-`t-`t-`t-`t-`t-`t-`tledger.tsv:238-$($Matches[1])-3`ttranscripts/238-$($Matches[1])-3/"
    }
    else { $_ }
}
[IO.File]::WriteAllText((Join-Path $folder 'runs.tsv'), (($lines -join "`n") + "`n"))
$output = & bash (Join-Path $Repo 'evals/factory-baseline/compare-report.sh') $folder 2>&1
$code = $LASTEXITCODE
"== compare-report.sh (exit $code)"
$output
$reportPath = Join-Path $folder 'report.md'
$report = if (Test-Path -LiteralPath $reportPath) { Get-Content -LiteralPath $reportPath -Raw } else { '' }
'== report.md'
$report
if ($code -ne 0) { $failures.Add("compare-report.sh exited $code, not 0") }
if ($report -notmatch '(?m)^Stopped by the machine:$') { $failures.Add('the report has no list of runs stopped by the machine') }
foreach ($arm in 'old', 'new')
{
    if ($report -notmatch "(?m)^- #238 $arm rep 3: $([regex]::Escape($note))$") { $failures.Add("the report does not list #238 $arm rep 3 with its note") }
}
if ($report -notmatch '(?m)^Runs covered: 22 of 24$') { $failures.Add('the report does not give 22 of 24 runs covered') }
if ($report -notmatch [regex]::Escape('| API-equivalent USD | 2 | 10.00 | 10.00 | 10.00 | 2 | 15.00 | 15.00 | 15.00 |')) { $failures.Add('the #238 cost counts the setup-error runs') }
'== result'
$failures | ForEach-Object { "FAIL: $_" }
if ($failures.Count -eq 0) { 'PASS: the report lists the setup-error runs on their own and counts them in no metric' }
exit ([int]($failures.Count -gt 0))
