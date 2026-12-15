<#
.SYNOPSIS
    Lints a spec against the spec contract in SPEC-TEMPLATE.md.
.DESCRIPTION
    Reads a spec in Markdown (a file, or an issue body saved to one) and checks the rules that
    critique-spec step 1 lists: every template section present and filled in, every acceptance
    criterion with an ID, a scenario that reads 'Given <state>, when <trigger>', a verification
    run that is more than a test-runner call, a regression test (a command, or none) and a pass
    condition, in the five-column criteria table, a baseline with
    captured results, a door type with a reason and a sign-off on a one-way door, and a risk tier
    of T0, T1 or T2 with a reason.

    Once the Change plan has slices, it also checks that the plan carries the spec: each slice
    reads 'N. [kind] title (AC IDs)' with kind pin, tidy, behaviour or cleanup, a pin slice is
    followed by the tidy slice it pins, each slice has an indented 'Files:' line naming the files
    or globs it may touch, the slices are
    numbered 1 to N in order (the form has no dependency edges, so order is the only edge), every
    ID a slice names is an acceptance criterion, and every acceptance criterion is named by a
    slice.

    Prints one line per broken rule, naming the section and the text at fault, and exits 1. A
    spec that breaks no rule prints "Lint: pass." and exits 0. A file that cannot be read exits 2.

    The Change plan section may be empty until /to-change-plan writes it. -RequireChangePlan
    makes an empty plan a failure.
.EXAMPLE
    pwsh -NoProfile -File ./Test-SpecContract.ps1 -Path spec.md
.EXAMPLE
    gh issue view 400 --json body --jq .body > spec.md
    pwsh -NoProfile -File ./Test-SpecContract.ps1 -Path spec.md -RequireChangePlan
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $Path,

    [switch] $RequireChangePlan
)

$sectionNames = @(
    'Problem', 'Objective', 'Public surface', 'Non-goals', 'Door type', 'Risk tier', 'Baseline',
    'Acceptance criteria', 'Health floor', 'Decisions', 'Change plan'
)

if (-not (Test-Path -LiteralPath $Path -PathType Leaf))
{
    Write-Error "Spec not found: $Path"
    exit 2
}

$text = (Get-Content -LiteralPath $Path -Raw) -replace "`r`n", "`n"
$failures = [System.Collections.Generic.List[string]]::new()

# Section bodies by heading. A heading inside a fenced code block is content.
$sections = @{}
$current = $null
$inFence = $false
foreach ($line in $text -split "`n")
{
    if ($line -match '^\s*(```|~~~)')
    {
        $inFence = -not $inFence
    }
    elseif (-not $inFence -and $line -match '^##\s+(.+?)\s*$')
    {
        $current = $Matches[1]
        if (-not $sections.ContainsKey($current))
        {
            $sections[$current] = [System.Collections.Generic.List[string]]::new()
        }
        continue
    }
    if ($null -ne $current)
    {
        $sections[$current].Add($line)
    }
}

function Test-Blank
{
    param([string] $Value)
    # A template placeholder such as <what happens> counts as blank.
    $trimmed = $Value.Trim().Trim('`').Trim()
    return $trimmed -eq '' -or $trimmed -match '^<[^>]*>$'
}

$termsPath = Join-Path $PSScriptRoot 'contract-terms.txt'
$terms = foreach ($line in Get-Content -LiteralPath $termsPath -ErrorAction Stop)
{
    if ($line -notmatch '^\s*[^#\s]') { continue }
    $kind, $words = $line.Trim() -split '\s+', 2
    [pscustomobject]@{ Kind = $kind; Words = $words }
}
$runners = foreach ($term in $terms | Where-Object Kind -EQ 'runner')
{
    @($term.Words -split '\s+' | ForEach-Object { [regex]::Escape($_) }) -join '\s+'
}
$runnerPattern = '(?i)\b(' + ($runners -join '|') + ')\b'
$notRunPattern = @($terms | Where-Object Kind -EQ 'not-run' | ForEach-Object { [regex]::Escape($_.Words) }) -join '|'

function Test-TestRunnerOnly
{
    param([string] $Value)
    $commands = @([regex]::Matches($Value, '`([^`]+)`') | ForEach-Object { $_.Groups[1].Value })
    if ($commands.Count -eq 0) { $commands = @($Value) }
    return @($commands | Where-Object { $_ -notmatch $runnerPattern }).Count -eq 0
}

function Get-WordCount
{
    param([string] $Value)
    return @([regex]::Matches($Value, '[\p{L}\p{N}]+')).Count
}

function Get-Body
{
    param([string] $Name)
    if (-not $sections.ContainsKey($Name)) { return $null }
    return ($sections[$Name] -join "`n").Trim()
}

foreach ($name in $sectionNames)
{
    $body = Get-Body $name
    if ($null -eq $body)
    {
        $failures.Add("${name}: the section is missing.")
    }
    elseif (Test-Blank $body)
    {
        if ($name -ne 'Change plan' -or $RequireChangePlan)
        {
            $failures.Add("${name}: the section is empty.")
        }
    }
}

$door = Get-Body 'Door type'
if ($door)
{
    $kind = [regex]::Match($door, '\b(one|two)-way\b', 'IgnoreCase')
    if (-not $kind.Success)
    {
        $failures.Add("Door type: names neither one-way nor two-way: '$door'.")
    }
    else
    {
        $reason = ($door -split "`n" | Where-Object { $_ -notmatch '^\s*Sign-off:' }) -join ' '
        $reason = $reason.Remove($kind.Index, $kind.Length) -replace '(?i)\bdoor\b', ''
        if ((Get-WordCount $reason) -lt 2)
        {
            $failures.Add("Door type: gives no reason: '$door'.")
        }
        if ($kind.Groups[1].Value -ieq 'one')
        {
            $signOff = [regex]::Match($door, '(?im)^\s*Sign-off:\s*(?<who>.+?)\s+(?<date>\d{4}-\d{2}-\d{2})\s*$')
            $parsed = [datetime]::MinValue
            $validDate = $signOff.Success -and [datetime]::TryParseExact(
                $signOff.Groups['date'].Value, 'yyyy-MM-dd',
                [Globalization.CultureInfo]::InvariantCulture,
                [Globalization.DateTimeStyles]::None, [ref] $parsed)
            if (-not $validDate -or (Test-Blank $signOff.Groups['who'].Value))
            {
                $failures.Add("Door type: a one-way door needs a 'Sign-off: <who> <yyyy-MM-dd>' line.")
            }
        }
    }
}

# The Budget line is not part of the reason.
$tier = Get-Body 'Risk tier'
if ($tier)
{
    $tierText = ($tier -split "`n" | Where-Object { $_ -notmatch '^\s*Budget:' }) -join ' '
    $level = [regex]::Match($tierText, '\bT(\d+)\b')
    if (-not $level.Success -or [int] $level.Groups[1].Value -gt 2)
    {
        $failures.Add("Risk tier: the tier is not T0, T1 or T2: '$tier'.")
    }
    else
    {
        $reason = $tierText.Remove($level.Index, $level.Length) -replace '(?i)\btier\b', ''
        if ((Get-WordCount $reason) -lt 2)
        {
            $failures.Add("Risk tier: gives no reason: '$tier'.")
        }
    }
}

# Each entry reads '- `command` → result'.
$baseline = Get-Body 'Baseline'
if ($baseline)
{
    $entries = @($baseline -split "`n" | Where-Object { $_ -match '^\s*[-*]\s+' })
    if ($entries.Count -eq 0)
    {
        $failures.Add('Baseline: lists no command with its result.')
    }
    foreach ($entry in $entries)
    {
        $item = ($entry -replace '^\s*[-*]\s+', '').Trim()
        $split = [regex]::Match($item, '^(?<cmd>.*?)\s*(?:→|\s->)\s*(?<result>.*)$')
        if (-not $split.Success -or (Test-Blank $split.Groups['cmd'].Value) -or (Test-Blank $split.Groups['result'].Value))
        {
            $failures.Add("Baseline: no captured result for '$item'.")
        }
    }
}

$scenarioFolder = $null
$criteria = Get-Body 'Acceptance criteria'
if ($criteria)
{
    $scenariosLine = [regex]::Match($criteria, '(?m)^Scenarios:\s*`(?<folder>[^`]+)`\s+sha256\s+`[0-9a-f]{64}`\s*$')
    if ($scenariosLine.Success)
    {
        $scenarioFolder = $scenariosLine.Groups['folder'].Value.TrimEnd('/') + '/'
    }
    else
    {
        $failures.Add("Scenarios: the Acceptance criteria section has no line 'Scenarios: ``<folder>/`` sha256 ``<sha256 of frozen.sha256>``' under the table.")
    }
    $scriptPattern = if ($scenarioFolder) { [regex]::Escape($scenarioFolder) + 'AC\d+-[^\s`/|]+\.ps1' } else { '\bAC\d+-[^\s`/|]+\.ps1' }
    $tableLines = @($criteria -split "`n" | Where-Object { $_ -match '^\s*\|' })
    $rows = @($tableLines | Select-Object -Skip 1 | Where-Object { $_ -notmatch '^\s*\|?\s*:?-{3,}' })
    $expectedHeader = '| ID | Scenario | Verification run | Regression test | Pass condition |'
    $header = if ($tableLines.Count -gt 0) { @(($tableLines[0].Trim() -replace '^\||\|$', '') -split '\|' | ForEach-Object { $_.Trim() }) } else { @() }
    if ($tableLines.Count -gt 0 -and ($header -join '|') -ne 'ID|Scenario|Verification run|Regression test|Pass condition')
    {
        $failures.Add("Acceptance criteria: the table header is '$($tableLines[0].Trim())'; use '$expectedHeader'.")
    }
    if ($rows.Count -eq 0)
    {
        $failures.Add('Acceptance criteria: the table has no criteria.')
    }
    $ids = @{}
    $vague = '^(it\s+)?((works|behaves)(\s+correctly|\s+as\s+expected)?|is\s+correct|correct|as\s+expected)$'
    foreach ($row in $rows)
    {
        # Split on pipes that are not escaped, so `a \| b` stays in one cell.
        $cells = @(($row.Trim() -replace '^\||\|$', '') -split '(?<!\\)\|' | ForEach-Object { $_.Trim() })
        $id = $cells[0]
        $label = if (Test-Blank $id) { "row '$($row.Trim())'" } else { $id }
        if ($cells.Count -lt 5)
        {
            $failures.Add("Acceptance criteria: $label has fewer than five columns.")
            continue
        }
        if (Test-Blank $id)
        {
            $failures.Add("Acceptance criteria: $label has no ID.")
        }
        elseif ($ids.ContainsKey($id))
        {
            $failures.Add("Acceptance criteria: $id is used by more than one criterion.")
        }
        else
        {
            $ids[$id] = $true
        }
        $columns = @{ 1 = 'scenario'; 2 = 'verification run'; 3 = 'regression test'; 4 = 'pass condition' }
        foreach ($column in 1, 2, 3, 4)
        {
            if (Test-Blank $cells[$column])
            {
                $failures.Add("Acceptance criteria: $label has no $($columns[$column]).")
            }
        }
        if (-not (Test-Blank $cells[1]) -and $cells[1] -notmatch '(?i)^\s*given\b.+\bwhen\b\s*\S')
        {
            $failures.Add("Acceptance criteria: $label has a scenario that does not read 'Given <state>, when <trigger>': '$($cells[1])'.")
        }
        $kind = [regex]::Match($cells[1], "\((?<kind>$notRunPattern|judged)\b[^()]*\)\s*$").Groups['kind'].Value
        if (-not $kind -and -not (Test-Blank $cells[2]) -and $cells[2] -notmatch $scriptPattern)
        {
            $failures.Add("Acceptance criteria: $label has no scenario script as its verification run: name its ``AC<n>-<slug>.ps1`` in the Scenarios folder, or end its scenario with (after merge), (attended: <why>) or (judged: <what the reader checks>).")
        }
        if ($kind -ne 'judged' -and -not (Test-Blank $cells[2]) -and (Test-TestRunnerOnly $cells[2]))
        {
            $failures.Add("Acceptance criteria: $label has a verification run that is only a test-runner call: '$($cells[2])'. Run the tool as it ships; put the test in the Regression test column.")
        }
        $pass = $cells[4].Trim().TrimEnd('.').Trim()
        if (-not (Test-Blank $pass) -and $pass -match $vague)
        {
            $failures.Add("Acceptance criteria: $label has a pass condition that names no observable result: '$($cells[4])'.")
        }
    }
}

$plan = Get-Body 'Change plan'
if ($plan -and $null -ne $ids -and $ids.Count -gt 0)
{
    $carried = @{}
    $expected = 1
    $pinned = $null
    $withFiles = @{}
    $current = $null
    $probe = "$($scenarioFolder)AC1-probe.ps1"
    foreach ($line in $plan -split "`n")
    {
        if ($line -match '^\s+Files:\s*(?<files>.*)$')
        {
            $coversFolder = $scenarioFolder -and @($Matches['files'] -split '[\s,;]+' | ForEach-Object { $_.Trim('`', '(', ')', '"', "'") -replace '^\./', '' } | Where-Object {
                    $glob = [regex]::Escape($_.TrimEnd('/')).Replace('\*', '.*').Replace('\?', '.')
                    $_ -and ($_.StartsWith($scenarioFolder) -or [regex]::IsMatch($probe, "^$glob(/.*)?$"))
                }).Count -gt 0
            if ($null -ne $current -and $coversFolder)
            {
                $failures.Add("Change plan: slice $current names the scenario folder $scenarioFolder in its Files line; no slice may change a frozen scenario.")
            }
            if ($null -ne $current -and -not (Test-Blank $Matches['files']))
            {
                $withFiles[$current] = $true
            }
            continue
        }
        if ($line -notmatch '^\s*\d+\.\s')
        {
            continue
        }
        $current = $null
        $slice = [regex]::Match($line, '^\s*(?<n>\d+)\.\s+\[(?<kind>[^\]]+)\]\s+(?<title>.+?)\s*$')
        if (-not $slice.Success)
        {
            $failures.Add("Change plan: '$($line.Trim())' is not a slice in the form 'N. [kind] title (AC IDs)'.")
            continue
        }
        $number = [int] $slice.Groups['n'].Value
        $current = $number
        $withFiles[$number] = $false
        if ($number -ne $expected)
        {
            $failures.Add("Change plan: slice $number is out of order; slice $expected comes next.")
        }
        $expected = $number + 1
        $kind = $slice.Groups['kind'].Value.Trim()
        if ($kind -notin 'pin', 'tidy', 'behaviour', 'behavior', 'cleanup')
        {
            $failures.Add("Change plan: slice $number has kind '$kind'; use pin, tidy, behaviour or cleanup.")
        }
        if ($null -ne $pinned -and $kind -ne 'tidy')
        {
            $failures.Add("Change plan: pin slice $pinned is not followed by the tidy slice it pins.")
        }
        $pinned = if ($kind -eq 'pin') { $number } else { $null }
        $named = [regex]::Match($slice.Groups['title'].Value, '\(([^()]*)\)$')
        if ($named.Success)
        {
            foreach ($ref in [regex]::Matches($named.Groups[1].Value, '\b[A-Za-z]+\d+\b'))
            {
                if ($ids.ContainsKey($ref.Value))
                {
                    $carried[$ref.Value] = $true
                }
                else
                {
                    $failures.Add("Change plan: slice $number names $($ref.Value), which is not an acceptance criterion.")
                }
            }
        }
    }
    foreach ($number in $withFiles.Keys | Sort-Object)
    {
        if (-not $withFiles[$number])
        {
            $failures.Add("Change plan: slice $number has no indented 'Files:' line naming the files it may touch.")
        }
    }
    if ($null -ne $pinned)
    {
        $failures.Add("Change plan: pin slice $pinned is not followed by the tidy slice it pins.")
    }
    if ($expected -eq 1 -and $RequireChangePlan)
    {
        $failures.Add("Change plan: lists no slice in the form 'N. [kind] title (AC IDs)'.")
    }
    if ($expected -gt 1)
    {
        foreach ($id in $ids.Keys | Sort-Object)
        {
            if (-not $carried.ContainsKey($id))
            {
                $failures.Add("Change plan: $id is carried by no slice.")
            }
        }
    }
}

if ($failures.Count -gt 0)
{
    $failures | ForEach-Object { Write-Output $_ }
    exit 1
}
Write-Output 'Lint: pass.'
exit 0
