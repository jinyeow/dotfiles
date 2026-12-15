#Requires -Version 7
<#
.SYNOPSIS
    Redacts secrets from Verification run evidence before to-pullrequest posts it.
.DESCRIPTION
    Scans each file (a transcript, a key-output excerpt, a screenshot caption) and rewrites it in
    place with every match replaced by [REDACTED:<rule>]. gitleaks runs first when it is on PATH;
    the built-in rules always run: authorization headers, bearer tokens, gh auth token lines,
    secret-named variables in an environment dump, private key blocks, known token shapes and the
    user name in a home path.

    Prints one line per file, "<file>: clean" or "<file>: redacted <n> (<rules>)", then a line that
    says whether gitleaks ran. Exits 0 when every file was scanned, and 2 when a file cannot be
    read or written or gitleaks fails. Post nothing after an exit of 2.
.EXAMPLE
    pwsh -NoProfile -File ./Protect-Evidence.ps1 transcript-AC1.txt transcript-AC2.txt
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0, ValueFromRemainingArguments)]
    [string[]] $Path
)

$ErrorActionPreference = 'Stop'

$secretName = '[A-Za-z0-9_]*(?:TOKEN|SECRET|PASSWORD|PASSWD|API_?KEY|ACCESS_?KEY|PRIVATE_?KEY|CREDENTIALS?|CONNECTION_?STRING)[A-Za-z0-9_]*'
$rules = [ordered]@{
    'private-key' = @('-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?(?:-----END [A-Z ]*PRIVATE KEY-----|\z)', '[REDACTED:private-key]')
    'authorization' = @('(?i)(\b(?:proxy-)?authorization[^\S\n]*[:=][^\S\n]*)(?!\[REDACTED)[^"''\r\n]+', '$1[REDACTED:authorization]')
    'bearer' = @('(?i)(\bbearer\s+)[A-Za-z0-9._~+/=-]{8,}', '$1[REDACTED:bearer]')
    'token-line' = @('(?im)^([^\S\n]*\W?[^\S\n]*token:[^\S\n]*)(?!\[REDACTED)\S+', '$1[REDACTED:token]')
    'secret-variable' = @("(?im)^([^\S\n]*(?:export[^\S\n]+|set[^\S\n]+|\`$env:)?$secretName(?:[^\S\n]*[=:][^\S\n]*|[^\S\n]{2,}))(?!\[REDACTED)\S.*$", '$1[REDACTED:secret-variable]')
    'github-token' = @('\b(?:gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{22,})\b', '[REDACTED:github-token]')
    'aws-key-id' = @('\b(?:AKIA|ASIA)[0-9A-Z]{16}\b', '[REDACTED:aws-key-id]')
    'api-key' = @('\bsk-(?:ant-|proj-)?[A-Za-z0-9_-]{20,}', '[REDACTED:api-key]')
    'slack-token' = @('\bxox[abposr]-[A-Za-z0-9-]{10,}', '[REDACTED:slack-token]')
    'jwt' = @('\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}', '[REDACTED:jwt]')
    'home-path' = @('(?i)(?<![\w/\\])(/home/|/Users/|[A-Z]:\\Users\\)(?!\[REDACTED)[^\\/\s''"`]+', '$1[REDACTED:user]')
}

$gitleaks = Get-Command gitleaks -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1

# The gitleaks findings for one file as RuleID and Secret pairs.
function Get-GitleaksFinding
{
    param([string] $File)
    $report = Join-Path ([IO.Path]::GetTempPath()) ('protect-evidence-' + [guid]::NewGuid() + '.json')
    try
    {
        $common = @('--no-banner', '--exit-code', '0', '--report-format', 'json', '--report-path', $report)
        & $gitleaks.Source dir $File @common 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { & $gitleaks.Source detect --no-git --source $File @common 2>&1 | Out-Null }
        if ($LASTEXITCODE -ne 0) { throw "gitleaks exited $LASTEXITCODE" }
        if (-not (Test-Path -LiteralPath $report)) { return @() }
        return @(Get-Content -LiteralPath $report -Raw | ConvertFrom-Json)
    }
    finally
    {
        Remove-Item -LiteralPath $report -Force -ErrorAction SilentlyContinue
    }
}

$failed = $false
foreach ($file in $Path)
{
    try
    {
        $text = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $file).ProviderPath)
        $counts = [ordered]@{}
        if ($gitleaks)
        {
            foreach ($finding in Get-GitleaksFinding $file)
            {
                if (-not $finding.Secret -or -not $text.Contains($finding.Secret)) { continue }
                $name = "gitleaks-$($finding.RuleID)"
                $counts[$name] = [int]$counts[$name] + ([regex]::Matches($text, [regex]::Escape($finding.Secret))).Count
                $text = $text.Replace($finding.Secret, "[REDACTED:$name]")
            }
        }
        foreach ($name in $rules.Keys)
        {
            $pattern, $replacement = $rules[$name]
            $found = ([regex]::Matches($text, $pattern)).Count
            if ($found)
            {
                $counts[$name] = [int]$counts[$name] + $found
                $text = [regex]::Replace($text, $pattern, $replacement)
            }
        }
        if ($counts.Count)
        {
            [IO.File]::WriteAllText((Resolve-Path -LiteralPath $file).ProviderPath, $text)
            $total = ($counts.Values | Measure-Object -Sum).Sum
            "${file}: redacted $total ($(@($counts.Keys) -join ', '))"
        }
        else
        {
            "${file}: clean"
        }
    }
    catch
    {
        "${file}: not scanned: $($_.Exception.Message)"
        $failed = $true
    }
}
if ($gitleaks) { 'gitleaks: ran' } else { 'gitleaks: not on PATH; the built-in rules ran alone' }
if ($failed) { exit 2 }
exit 0
