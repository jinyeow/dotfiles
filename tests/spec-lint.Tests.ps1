#Requires -Version 7
# Behavioural tests for ai-agents/skills/formalize-spec/scripts/Test-SpecContract.ps1, the spec
# lint that formalize-spec runs before publishing and critique-spec runs before its critic (#323).
# Each case starts from a spec that passes and breaks one rule.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:RepoRoot = Split-Path $PSScriptRoot -Parent
    $script:Script = Join-Path $script:RepoRoot 'ai-agents/skills/formalize-spec/scripts/Test-SpecContract.ps1'
    $script:Work = Join-Path ([IO.Path]::GetTempPath()) ('spec-lint-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $script:Work -Force | Out-Null

    $script:ValidSpec = @'
## Problem

Greetings keep the caller's padding.

## Objective

`Get-Greeting -Name ' Ada '` returns `Hello, Ada`.

## Public surface

- `Get-Greeting -Name <name>`: returns `Hello, <name>` with the name trimmed.

## Non-goals

- Localised greetings.

## Door type

`two-way`: a new function behind no public contract, reverted by one commit.

## Risk tier

`T0`: a string helper with unit tests.

Budget: 30

## Baseline

- `Invoke-Pester tests/greeting.Tests.ps1` → 4 passed, 0 failed
- `Get-Greeting -Name ' Ada '` → `Hello,  Ada `

## Acceptance criteria

| ID | Scenario | Verification run | Regression test | Pass condition |
|---|---|---|---|---|
| AC1 | Given a padded name, when it is greeted | `scenarios/1-trim/AC1-padded.ps1` | `Invoke-Pester tests/greeting.Tests.ps1` | prints `Hello, Ada` |
| AC2 | Given a name with no padding, when it is greeted | `scenarios/1-trim/AC2-plain.ps1` | none | prints `Hello, Ada` |

Scenarios: `scenarios/1-trim/` sha256 `0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef`

## Health floor

PSScriptAnalyzer reports nothing new; every Pester test passes.

## Decisions

`Get-Greeting` trims its input. The test seam is the function itself.

## Change plan

1. [behaviour] Trim the name in `Get-Greeting` (AC1, AC2)
   Files: `src/Greeting.ps1`, `tests/greeting.Tests.ps1`
'@
    # A Windows checkout gives this file CRLF line endings; Set-Section matches LF.
    $script:ValidSpec = $script:ValidSpec -replace "`r`n", "`n"

    function Invoke-Lint
    {
        param(
            [string] $Spec,
            [switch] $RequireChangePlan
        )
        $file = Join-Path $script:Work ([guid]::NewGuid().ToString() + '.md')
        Set-Content -LiteralPath $file -Value $Spec -NoNewline
        # `exit` in a script called with & only sets $LASTEXITCODE, so the lint runs in this process.
        $output = & $script:Script -Path $file -RequireChangePlan:$RequireChangePlan 2>&1
        [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = ($output -join "`n") }
    }

    function Add-SliceFiles
    {
        param([string] $Plan)
        $lines = foreach ($line in $Plan -split "`n")
        {
            $line
            if ($line -match '^\d+\.\s') { '   Files: `src/Greeting.ps1`' }
        }
        return $lines -join "`n"
    }

    function Set-Criteria
    {
        param([string] $Table)
        $scenarios = ([regex]::Match($script:ValidSpec, '(?m)^Scenarios: .*$')).Value
        return Set-Section $script:ValidSpec 'Acceptance criteria' "$Table`n`n$scenarios"
    }

    function Set-Section
    {
        param([string] $Spec, [string] $Name, [string] $Body)
        $pattern = "(?ms)^## $([regex]::Escape($Name))\n.*?(?=^## |\z)"
        return [regex]::Replace($Spec, $pattern, "## $Name`n`n$Body`n`n")
    }
}

AfterAll {
    Remove-Item -LiteralPath $script:Work -Recurse -Force -ErrorAction SilentlyContinue
}

Describe 'Test-SpecContract.ps1' {
    It 'passes a spec that meets the contract' {
        $result = Invoke-Lint $script:ValidSpec -RequireChangePlan
        $result.Output | Should -Be 'Lint: pass.'
        $result.ExitCode | Should -Be 0
    }

    It 'passes a spec with CRLF line endings' {
        (Invoke-Lint ($script:ValidSpec -replace "`n", "`r`n")).ExitCode | Should -Be 0
    }

    It 'exits 2 when the spec file does not exist' {
        & pwsh -NoProfile -File $script:Script -Path (Join-Path $script:Work 'missing.md') 2>&1 | Out-Null
        $LASTEXITCODE | Should -Be 2
    }

    Context 'sections' {
        It 'fails a spec with no Public surface section' {
            $spec = $script:ValidSpec -replace '(?ms)^## Public surface\n.*?(?=^## )', ''
            $result = Invoke-Lint $spec
            $result.ExitCode | Should -Be 1
            $result.Output | Should -Match 'Public surface: the section is missing'
        }

        It 'fails a missing section and names it' {
            $spec = $script:ValidSpec -replace '(?ms)^## Health floor\n.*?(?=^## )', ''
            $result = Invoke-Lint $spec
            $result.ExitCode | Should -Be 1
            $result.Output | Should -Match 'Health floor: the section is missing'
        }

        It 'fails an empty section' {
            $result = Invoke-Lint (Set-Section $script:ValidSpec 'Objective' '')
            $result.ExitCode | Should -Be 1
            $result.Output | Should -Match 'Objective: the section is empty'
        }

        It 'treats a template placeholder as empty' {
            (Invoke-Lint (Set-Section $script:ValidSpec 'Objective' '<a measurable end state>')).Output |
                Should -Match 'Objective: the section is empty'
        }

        It 'allows an empty change plan by default' {
            (Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' (Add-SliceFiles ''))).ExitCode | Should -Be 0
        }

        It 'fails an empty change plan with -RequireChangePlan' {
            $result = Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' (Add-SliceFiles '')) -RequireChangePlan
            $result.ExitCode | Should -Be 1
            $result.Output | Should -Match 'Change plan: the section is empty'
        }

        It 'ignores a heading inside a fenced code block' {
            $decisions = "Example output:`n`n``````text`n## Problem`n``````"
            (Invoke-Lint (Set-Section $script:ValidSpec 'Decisions' $decisions)).ExitCode | Should -Be 0
        }
    }

    Context 'acceptance criteria' {
        BeforeAll {
            $script:TableHead = "| ID | Scenario | Verification run | Regression test | Pass condition |`n|---|---|---|---|---|"
        }

        It 'fails a table with no criteria' {
            (Invoke-Lint (Set-Criteria $script:TableHead)).Output |
                Should -Match 'Acceptance criteria: the table has no criteria'
        }

        It 'fails a criterion with no pass condition' {
            $table = "$script:TableHead`n| AC1 | Given a padded name, when it is greeted | ``Get-Greeting`` | none |  |"
            $result = Invoke-Lint (Set-Criteria $table)
            $result.ExitCode | Should -Be 1
            $result.Output | Should -Match 'AC1 has no pass condition'
        }

        It 'fails a criterion with no ID' {
            $table = "$script:TableHead`n|  | Given a padded name, when it is greeted | ``Get-Greeting`` | none | prints ``Hello, Ada`` |"
            (Invoke-Lint (Set-Criteria $table)).Output | Should -Match 'has no ID'
        }

        It 'fails a criterion with no verification run' {
            $table = "$script:TableHead`n| AC1 | Given a padded name, when it is greeted | <command> | none | prints ``Hello, Ada`` |"
            (Invoke-Lint (Set-Criteria $table)).Output |
                Should -Match 'AC1 has no verification run'
        }

        It 'fails a criterion with no scenario' {
            $table = "$script:TableHead`n| AC1 |  | ``Get-Greeting`` | none | prints ``Hello, Ada`` |"
            (Invoke-Lint (Set-Criteria $table)).Output |
                Should -Match 'AC1 has no scenario'
        }

        It 'fails a pass condition of <PassCondition>' -TestCases @(
            @{ PassCondition = 'Works' }
            @{ PassCondition = 'is correct' }
            @{ PassCondition = 'As expected.' }
            @{ PassCondition = 'works as expected' }
        ) {
            $table = "$script:TableHead`n| AC1 | Given a padded name, when it is greeted | ``Get-Greeting`` | none | $PassCondition |"
            (Invoke-Lint (Set-Criteria $table)).Output |
                Should -Match 'AC1 has a pass condition that names no observable result'
        }

        It 'fails a scenario that does not read Given and when' {
            $table = "$script:TableHead`n| AC1 | The name is trimmed | ``Get-Greeting`` | none | prints ``Hello, Ada`` |"
            (Invoke-Lint (Set-Criteria $table)).Output |
                Should -Match "AC1 has a scenario that does not read 'Given <state>, when <trigger>'"
        }

        It 'fails a scenario with a given and no trigger' {
            $table = "$script:TableHead`n| AC1 | Given a padded name, when | ``Get-Greeting`` | none | prints ``Hello, Ada`` |"
            (Invoke-Lint (Set-Criteria $table)).Output |
                Should -Match 'AC1 has a scenario that does not read'
        }

        It 'accepts a lower-case given' {
            $table = "$script:TableHead`n| AC1 | given a padded name, when it is greeted | ``scenarios/1-trim/AC1-padded.ps1`` | none | prints ``Hello, Ada`` |`n| AC2 | Given a name with no padding, when it is greeted | ``scenarios/1-trim/AC2-plain.ps1`` | none | prints ``Hello, Ada`` |"
            (Invoke-Lint (Set-Criteria $table)).ExitCode | Should -Be 0
        }

        It 'fails a duplicated ID' {
            $row = "| AC1 | Given a padded name, when it is greeted | ``Get-Greeting`` | none | prints ``Hello, Ada`` |"
            (Invoke-Lint (Set-Criteria "$script:TableHead`n$row`n$row")).Output |
                Should -Match 'AC1 is used by more than one criterion'
        }

        It 'fails a row with fewer than five columns' {
            $table = "$script:TableHead`n| AC1 | Given a padded name, when it is greeted | ``Get-Greeting`` | none |"
            (Invoke-Lint (Set-Criteria $table)).Output |
                Should -Match 'AC1 has fewer than five columns'
        }

        It 'fails the four-column header and names the five-column one' {
            $table = "| ID | Scenario | Command or surface | Pass condition |`n|---|---|---|---|`n| AC1 | Given a padded name, when it is greeted | ``Get-Greeting`` | prints ``Hello, Ada`` |"
            $result = Invoke-Lint (Set-Criteria $table)
            $result.ExitCode | Should -Be 1
            $result.Output | Should -Match ([regex]::Escape('| ID | Scenario | Verification run | Regression test | Pass condition |'))
        }

        It 'fails a verification run that is only <Runner>' -TestCases @(
            @{ Runner = 'dotnet test --filter Greeting' }
            @{ Runner = 'Invoke-Pester tests/greeting.Tests.ps1' }
            @{ Runner = 'npm test' }
            @{ Runner = 'pytest tests' }
            @{ Runner = 'go test ./...' }
            @{ Runner = 'cargo test' }
        ) {
            $table = "$script:TableHead`n| AC1 | Given a padded name, when it is greeted | ``$Runner`` | none | prints ``Hello, Ada`` |`n| AC2 | Given a name with no padding, when it is greeted | ``Get-Greeting -Name Ada`` | none | prints ``Hello, Ada`` |"
            $result = Invoke-Lint (Set-Criteria $table)
            $result.ExitCode | Should -Be 1
            $result.Output | Should -Match 'AC1 has a verification run that is only a test-runner call'
            $result.Output | Should -Not -Match 'AC2 has a verification run'
        }

        It 'does not call a verification run that runs the tool and then a test runner only a test-runner call' {
            $table = "$script:TableHead`n| AC1 | Given a padded name, when it is greeted | ``Get-Greeting -Name ' Ada '``, then ``Invoke-Pester tests`` | none | prints ``Hello, Ada`` |`n| AC2 | Given a name with no padding, when it is greeted | ``Get-Greeting -Name Ada`` | none | prints ``Hello, Ada`` |"
            (Invoke-Lint (Set-Criteria $table)).Output | Should -Not -Match 'only a test-runner call'
        }

        It 'fails a verification run that is only a test runner written without backticks' {
            $table = "$script:TableHead`n| AC1 | Given a padded name, when it is greeted | Invoke-Pester tests | none | prints ``Hello, Ada`` |"
            $result = Invoke-Lint (Set-Criteria $table)
            $result.ExitCode | Should -Be 1
            $result.Output | Should -Match 'AC1 has a verification run that is only a test-runner call'
        }

        It 'does not call a verification run that names a surface without backticks a test-runner call' {
            $table = "$script:TableHead`n| AC1 | Given a padded name, when it is greeted | the greeting a person sees in the terminal | none | prints ``Hello, Ada`` |`n| AC2 | Given a name with no padding, when it is greeted | ``Get-Greeting -Name Ada`` | none | prints ``Hello, Ada`` |"
            (Invoke-Lint (Set-Criteria $table)).Output | Should -Not -Match 'only a test-runner call'
        }

        It 'fails a spec with no Scenarios line' {
            $result = Invoke-Lint ($script:ValidSpec -replace '(?m)^Scenarios: .*\n', '')
            $result.ExitCode | Should -Be 1
            $result.Output | Should -Match 'Scenarios: the Acceptance criteria section has no line'
        }

        It 'fails a Scenarios line whose hash is not a sha256' {
            $result = Invoke-Lint ($script:ValidSpec -replace '(?m)^(Scenarios: .* sha256 `)[0-9a-f]{64}', '${1}0123abcd')
            $result.ExitCode | Should -Be 1
            $result.Output | Should -Match 'Scenarios: the Acceptance criteria section has no line'
        }

        It 'fails a built criterion whose scenario script is outside the Scenarios folder' {
            $table = "$script:TableHead`n| AC1 | Given a padded name, when it is greeted | ``other/AC1-padded.ps1`` | none | prints ``Hello, Ada`` |`n| AC2 | Given a name with no padding, when it is greeted | ``scenarios/1-trim/AC2-plain.ps1`` | none | prints ``Hello, Ada`` |"
            (Invoke-Lint (Set-Criteria $table)).Output | Should -Match 'AC1 has no scenario script'
        }

        It 'fails a built criterion whose verification run is no scenario script, and names it' {
            $table = "$script:TableHead`n| AC1 | Given a padded name, when it is greeted | ``Get-Greeting -Name ' Ada '`` | none | prints ``Hello, Ada`` |`n| AC2 | Given a name with no padding, when it is greeted | ``scenarios/1-trim/AC2-plain.ps1`` | none | prints ``Hello, Ada`` |"
            $result = Invoke-Lint (Set-Criteria $table)
            $result.ExitCode | Should -Be 1
            $result.Output | Should -Match 'AC1 has no scenario script'
            $result.Output | Should -Not -Match 'AC2 has no scenario script'
        }

        It 'needs no scenario script for a criterion marked <Marker>' -TestCases @(
            @{ Marker = '(after merge)' }
            @{ Marker = '(attended: a costly comparison run)' }
            @{ Marker = '(judged: the reader checks the help text)' }
        ) {
            $table = "$script:TableHead`n| AC1 | Given a padded name, when it is greeted $Marker | the greeting a person reads | none | prints ``Hello, Ada`` |`n| AC2 | Given a name with no padding, when it is greeted | ``scenarios/1-trim/AC2-plain.ps1`` | none | prints ``Hello, Ada`` |"
            (Invoke-Lint (Set-Criteria $table)).ExitCode | Should -Be 0
        }

        It 'accepts a test-runner call as part of a judged criterion' {
            $table = "$script:TableHead`n| AC1 | Given the help text, when a person reads it (judged: it explains -Name) | ``Invoke-Pester tests`` and the help text | none | the help text explains -Name |`n| AC2 | Given a name with no padding, when it is greeted | ``scenarios/1-trim/AC2-plain.ps1`` | none | prints ``Hello, Ada`` |"
            (Invoke-Lint (Set-Criteria $table)).ExitCode | Should -Be 0
        }

        It 'treats a kind named before the end of the scenario as no marker' {
            $table = "$script:TableHead`n| AC1 | Given a spec with a (judged) criterion, when the lint runs | ``Get-Greeting`` | none | prints ``Hello, Ada`` |`n| AC2 | Given a name with no padding, when it is greeted | ``scenarios/1-trim/AC2-plain.ps1`` | none | prints ``Hello, Ada`` |"
            (Invoke-Lint (Set-Criteria $table)).Output | Should -Match 'AC1 has no scenario script'
        }

        It 'fails a blank regression test cell' {
            $table = "$script:TableHead`n| AC1 | Given a padded name, when it is greeted | ``Get-Greeting`` |  | prints ``Hello, Ada`` |"
            $result = Invoke-Lint (Set-Criteria $table)
            $result.ExitCode | Should -Be 1
            $result.Output | Should -Match 'AC1 has no regression test'
        }
    }

    Context 'baseline' {
        It 'fails a command with no captured result' {
            $result = Invoke-Lint (Set-Section $script:ValidSpec 'Baseline' '- `Invoke-Pester tests/greeting.Tests.ps1`')
            $result.ExitCode | Should -Be 1
            $result.Output | Should -Match 'Baseline: no captured result'
        }

        It 'fails a result left as the template placeholder' {
            (Invoke-Lint (Set-Section $script:ValidSpec 'Baseline' '- `Get-Greeting` → <result>')).Output |
                Should -Match 'Baseline: no captured result'
        }

        It 'accepts an ASCII arrow' {
            (Invoke-Lint (Set-Section $script:ValidSpec 'Baseline' '- `Get-Greeting` -> `Hello,  Ada `')).ExitCode |
                Should -Be 0
        }

        It 'fails a baseline with no command' {
            (Invoke-Lint (Set-Section $script:ValidSpec 'Baseline' 'Nothing was run.')).Output |
                Should -Match 'Baseline: lists no command'
        }
    }

    Context 'door type' {
        It 'fails a door type that names neither kind' {
            (Invoke-Lint (Set-Section $script:ValidSpec 'Door type' 'Easy to undo with one commit.')).Output |
                Should -Match 'Door type: names neither one-way nor two-way'
        }

        It 'fails a door type with no reason' {
            (Invoke-Lint (Set-Section $script:ValidSpec 'Door type' '`two-way` door.')).Output |
                Should -Match 'Door type: gives no reason'
        }

        It 'fails a one-way door with no sign-off' {
            $result = Invoke-Lint (Set-Section $script:ValidSpec 'Door type' '`one-way`: it changes the stored data format.')
            $result.ExitCode | Should -Be 1
            $result.Output | Should -Match 'one-way door needs a ''Sign-off'
        }

        It 'fails a one-way door whose sign-off has no valid date' {
            $door = "``one-way``: it changes the stored data format.`nSign-off: the owner 2026-13-40"
            (Invoke-Lint (Set-Section $script:ValidSpec 'Door type' $door)).Output | Should -Match 'one-way door needs'
        }

        It 'passes a one-way door with a sign-off' {
            $door = "``one-way``: it changes the stored data format.`nSign-off: the owner 2026-12-05"
            (Invoke-Lint (Set-Section $script:ValidSpec 'Door type' $door)).ExitCode | Should -Be 0
        }
    }

    Context 'risk tier' {
        It 'fails a tier outside T0 to T2' {
            (Invoke-Lint (Set-Section $script:ValidSpec 'Risk tier' '`T3`: a string helper with unit tests.')).Output |
                Should -Match 'Risk tier: the tier is not T0, T1 or T2'
        }

        It 'fails a tier with no reason' {
            (Invoke-Lint (Set-Section $script:ValidSpec 'Risk tier' "``T1``.`n`nBudget: 90")).Output |
                Should -Match 'Risk tier: gives no reason'
        }
    }
}

Describe 'Test-SpecContract.ps1 change plan coverage' {
    It 'passes a plan that carries every criterion' {
        $plan = "1. [tidy] Extract the name formatter ()`n2. [behaviour] Trim the name (AC1)`n3. [cleanup] Drop the old formatter (AC2)"
        (Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' (Add-SliceFiles $plan)) -RequireChangePlan).ExitCode | Should -Be 0
    }

    It 'passes a pin slice followed by its tidy slice' {
        $plan = "1. [pin] Pin the formatter's output`n2. [tidy] Extract the name formatter`n3. [behaviour] Trim the name (AC1, AC2)"
        (Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' (Add-SliceFiles $plan)) -RequireChangePlan).ExitCode | Should -Be 0
    }

    It 'fails a pin slice followed by a behaviour slice' {
        $plan = "1. [pin] Pin the formatter's output`n2. [behaviour] Trim the name (AC1, AC2)"
        (Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' (Add-SliceFiles $plan))).Output |
            Should -Match 'pin slice 1 is not followed by the tidy slice it pins'
    }

    It 'fails a pin slice at the end of the plan' {
        $plan = "1. [behaviour] Trim the name (AC1, AC2)`n2. [pin] Pin the formatter's output"
        (Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' (Add-SliceFiles $plan))).Output |
            Should -Match 'pin slice 2 is not followed by the tidy slice it pins'
    }

    It 'fails a criterion that no slice carries' {
        $result = Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' (Add-SliceFiles '1. [behaviour] Trim the name (AC1)'))
        $result.ExitCode | Should -Be 1
        $result.Output | Should -Match 'Change plan: AC2 is carried by no slice'
    }

    It 'fails a slice that names a criterion the spec does not have' {
        $plan = "1. [behaviour] Trim the name (AC1, AC2, AC9)"
        (Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' (Add-SliceFiles $plan))).Output |
            Should -Match 'slice 1 names AC9, which is not an acceptance criterion'
    }

    It 'fails slices that are out of order' {
        $plan = "1. [tidy] Extract the name formatter`n3. [behaviour] Trim the name (AC1, AC2)"
        (Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' (Add-SliceFiles $plan))).Output |
            Should -Match 'slice 3 is out of order; slice 2 comes next'
    }

    It 'fails a slice with an unknown kind' {
        (Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' (Add-SliceFiles '1. [feature] Trim the name (AC1, AC2)'))).Output |
            Should -Match "slice 1 has kind 'feature'"
    }

    It 'fails a numbered line with no kind' {
        (Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' (Add-SliceFiles '1. Trim the name (AC1, AC2)'))).Output |
            Should -Match "'1. Trim the name \(AC1, AC2\)' is not a slice"
    }

    It 'fails a plan with no slices under -RequireChangePlan' {
        (Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' (Add-SliceFiles 'To be written.')) -RequireChangePlan).Output |
            Should -Match 'Change plan: lists no slice'
    }

    It 'fails a slice with no Files line' {
        (Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' '1. [behaviour] Trim the name (AC1, AC2)')).Output |
            Should -Match "slice 1 has no indented 'Files:' line"
    }

    It 'fails a slice whose Files line is empty' {
        $plan = "1. [behaviour] Trim the name (AC1, AC2)`n   Files:"
        (Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' $plan)).Output |
            Should -Match "slice 1 has no indented 'Files:' line"
    }

    It 'fails a slice whose Files line names the scenario folder' {
        $plan = "1. [behaviour] Trim the name (AC1, AC2)`n   Files: ``src/Greeting.ps1``, ``scenarios/1-trim/AC1-padded.ps1``"
        $result = Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' $plan)
        $result.ExitCode | Should -Be 1
        $result.Output | Should -Match 'slice 1 .*scenarios/1-trim'
    }

    It 'fails a slice whose Files line covers the scenario folder with <Entry>' -TestCases @(
        @{ Entry = '``scenarios/**``' }
        @{ Entry = '``scenarios/``' }
        @{ Entry = '``scenarios/1-trim/``' }
        @{ Entry = '; ``scenarios/1-trim/AC1-padded.ps1``' }
        @{ Entry = 'edit ``./scenarios/1-trim/AC1-padded.ps1``' }
        @{ Entry = '(new, see ``scenarios/1-trim/``)' }
        @{ Entry = '``src/[Greeting.ps1`` ``scenarios/1-trim/AC1-padded.ps1``' }
    ) {
        $plan = "1. [behaviour] Trim the name (AC1, AC2)`n   Files: ``src/Greeting.ps1``, $Entry"
        $result = Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' $plan)
        $result.ExitCode | Should -Be 1
        $result.Output | Should -Match 'slice 1 .*scenarios/1-trim'
    }

    It 'passes a slice whose Files line names a sibling of the scenario folder' {
        $plan = "1. [behaviour] Trim the name (AC1, AC2)`n   Files: ``src/Greeting.ps1``, ``scenarios/1-trim-v2/AC1-a.ps1``"
        (Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' $plan)).ExitCode | Should -Be 0
    }

    It 'skips coverage while the plan is empty' {
        (Invoke-Lint (Set-Section $script:ValidSpec 'Change plan' (Add-SliceFiles ''))).ExitCode | Should -Be 0
    }
}

Describe 'spec lint wiring' {
    It 'is run by <Skill>' -TestCases @(
        @{ Skill = 'formalize-spec' }
        @{ Skill = 'critique-spec' }
    ) {
        Get-Content (Join-Path $script:RepoRoot "ai-agents/skills/$Skill/SKILL.md") -Raw |
            Should -Match 'Test-SpecContract\.ps1'
    }
}

# evidence-counts.sh (the factory comparison) and the lint read the same contract-terms.txt. Each
# runner and marker goes through both, and they must agree (#366).
Describe 'contract terms parity with evidence-counts.sh' {
    BeforeDiscovery {
        . (Join-Path $PSScriptRoot 'Resolve-TestBash.ps1')
        $noBash = -not (Resolve-TestBash)
        $terms = @(Get-Content (Join-Path (Split-Path $PSScriptRoot -Parent) 'ai-agents/skills/formalize-spec/scripts/contract-terms.txt') |
                Where-Object { $_ -match '^\s*[^#\s]' } | ForEach-Object {
                    $kind, $words = $_.Trim() -split '\s+', 2
                    @{ Kind = $kind; Words = $words }
                })
        $runCases = @($terms | Where-Object Kind -EQ 'runner' | ForEach-Object { @{ Cell = "``$($_.Words) tests``"; Runner = $true } }) + @(
            @{ Cell = '`Get-Greeting -Name Ada`'; Runner = $false }
            @{ Cell = '`Get-Greeting -Name Ada`, then `Invoke-Pester tests`'; Runner = $false }
            @{ Cell = 'Invoke-Pester tests'; Runner = $true }
            @{ Cell = '`pytestish run`'; Runner = $false }
        )
        $markerCases = @($terms | Where-Object Kind -EQ 'not-run' | ForEach-Object { @{ Words = $_.Words } })
    }

    BeforeAll {
        . (Join-Path $PSScriptRoot 'Resolve-TestBash.ps1')
        $script:Bash = Resolve-TestBash
        $script:CountsScript = (Join-Path $script:RepoRoot 'evals/factory-baseline/evidence-counts.sh') -replace '\\', '/'

        # Counts for a one-criterion spec whose PR Evidence row has this Verification run cell.
        function Get-EvidenceCount
        {
            param([string] $Cell)
            $spec = Join-Path $script:Work ([guid]::NewGuid().ToString() + '-spec.md')
            $pr = Join-Path $script:Work ([guid]::NewGuid().ToString() + '-pr.md')
            Set-Content -LiteralPath $spec -Value '| AC1 | Given a name, when it is greeted |'
            Set-Content -LiteralPath $pr -Value "| AC1 | $Cell | PASS |"
            $out = & $script:Bash -c 'source "$1" && evidence_counts "$2" "$3"' bash $script:CountsScript ($spec -replace '\\', '/') ($pr -replace '\\', '/')
            $real, $test, $missing = "$out" -split "`t"
            [pscustomobject]@{ Real = [int]$real; Test = [int]$test; Missing = [int]$missing }
        }
    }

    It 'agrees on whether <Cell> is only a test-runner call' -TestCases $runCases -Skip:$noBash {
        $table = "| ID | Scenario | Verification run | Regression test | Pass condition |`n|---|---|---|---|---|`n| AC1 | Given a padded name, when it is greeted | $Cell | none | prints ``Hello, Ada`` |"
        $lintSays = (Invoke-Lint (Set-Criteria $table)).Output -match 'AC1 has a verification run that is only a test-runner call'
        $counts = Get-EvidenceCount $Cell
        $lintSays | Should -Be $Runner
        $counts.Test | Should -Be ([int]$Runner)
        $counts.Real | Should -Be ([int](-not $Runner))
    }

    It 'agrees that <Words> is a criterion the build does not run' -TestCases $markerCases -Skip:$noBash {
        $table = "| ID | Scenario | Verification run | Regression test | Pass condition |`n|---|---|---|---|---|`n| AC1 | Given a padded name, when it is greeted ($Words`: checked by hand) | ``Get-Greeting -Name Ada`` | none | prints ``Hello, Ada`` |"
        (Invoke-Lint (Set-Criteria $table)).Output | Should -Not -Match 'AC1 has no scenario script'
        (Get-EvidenceCount $Words).Missing | Should -Be 1
    }

    It 'counts a pending Evidence row as missing' -Skip:$noBash {
        (Get-EvidenceCount 'pending').Missing | Should -Be 1
    }
}
