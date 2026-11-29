#Requires -Version 7
# Behavioural tests for git/templates/hooks/prepare-commit-msg.ps1 and its POSIX-sh
# sibling prepare-commit-msg.sh. Both variants are driven directly (not through the
# sh dispatcher, which just picks one based on pwsh availability) against a throwaway
# git repo + a fake COMMIT_EDITMSG file, so the suite exercises the shipped hooks
# rather than copies that could drift from them.
#
# Regression coverage: -match is case-insensitive in PowerShell, so branch
# feature/fix-123 used to get a bogus "Refs: fix-123" trailer from the ps1 variant
# (the ticket regex's [A-Z] classes matched the lowercase "fix" case-insensitively).
# The sh variant used [A-Z][A-Z]* (1+ letters) for the project key, which wrongly
# accepted single-letter keys like "A-123" that JIRA never issues (keys are >= 2
# chars) — both fixed here.
#
# Every git call sees an empty global config and no system config, so the developer's own
# settings (such as hooks.adoInlineWorkItem from git/gitconfig-work) cannot change what
# the hooks do.

# Discovery-time constant: -ForEach is evaluated during Pester's discovery pass,
# before any BeforeAll runs, so this must be a plain script-scope variable, not
# something assigned inside BeforeAll (which would leave -ForEach with nothing to
# iterate and silently produce zero tests).
$script:Variants = @(
    @{ Variant = 'ps1' }
    @{ Variant = 'sh' }
)

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    . (Join-Path $PSScriptRoot 'Resolve-TestBash.ps1')

    $script:RepoRoot = Split-Path $PSScriptRoot -Parent
    $script:HooksDir = Join-Path $script:RepoRoot 'git/templates/hooks'
    $script:HookPs1 = Join-Path $script:HooksDir 'prepare-commit-msg.ps1'
    $script:HookSh = Join-Path $script:HooksDir 'prepare-commit-msg.sh'
    $script:TestBash = Resolve-TestBash

    $script:Root = Join-Path ([IO.Path]::GetTempPath()) ('pcm-config-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $script:Root -Force | Out-Null
    $emptyGlobal = Join-Path $script:Root 'empty.gitconfig'
    Set-Content -Path $emptyGlobal -Value '' -NoNewline

    $script:SavedEnv = @{}
    foreach ($name in 'GIT_CONFIG_GLOBAL', 'GIT_CONFIG_NOSYSTEM')
    {
        $script:SavedEnv[$name] = [Environment]::GetEnvironmentVariable($name)
    }
    $env:GIT_CONFIG_GLOBAL = $emptyGlobal
    $env:GIT_CONFIG_NOSYSTEM = '1'

    function New-TestRepo
    {
        $root = Join-Path ([IO.Path]::GetTempPath()) ('pcm-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $root -Force | Out-Null
        & git -C $root init -q . 2>&1 | Out-Null
        & git -C $root config user.email 'test@example.invalid' 2>&1 | Out-Null
        & git -C $root config user.name 'Test' 2>&1 | Out-Null
        return $root
    }

    # Points HEAD at an unborn branch of the given name, without needing a commit —
    # avoids depending on whatever default branch name the local git/global config
    # would otherwise pick.
    function Set-TestBranch
    {
        param([string] $Repo, [string] $Branch)
        & git -C $Repo symbolic-ref HEAD "refs/heads/$Branch" 2>&1 | Out-Null
    }

    function Invoke-Hook
    {
        param(
            [ValidateSet('ps1', 'sh')] [string] $Variant,
            [string] $Repo,
            [string] $MsgFile,
            [string] $Source = '',
            # Return the hook's stdout and stderr lines as strings instead of discarding them.
            [switch] $PassThru
        )
        Push-Location $Repo
        try
        {
            if ($Variant -eq 'ps1')
            {
                $output = & pwsh -NoProfile -File $script:HookPs1 $MsgFile $Source 2>&1
            }
            else
            {
                if (-not $script:TestBash)
                {
                    throw 'No usable bash found; Resolve-TestBash returned $null.'
                }
                $output = & $script:TestBash $script:HookSh $MsgFile $Source 2>&1
            }
            if ($PassThru) { return @($output | ForEach-Object { "$_" }) }
        }
        finally
        {
            Pop-Location
        }
    }
}

AfterAll {
    # [NullString]::Value unsets a variable that was unset before. A plain $null reaches
    # .NET as ''.
    foreach ($name in $script:SavedEnv.Keys)
    {
        $value = if ($null -eq $script:SavedEnv[$name]) { [NullString]::Value } else { $script:SavedEnv[$name] }
        [Environment]::SetEnvironmentVariable($name, $value)
    }
    Remove-Item -Path $script:Root -Recurse -Force -ErrorAction SilentlyContinue
}

Describe 'prepare-commit-msg hooks (ps1 + sh)' {
    BeforeEach {
        $script:Repo = New-TestRepo
        $script:MsgFile = Join-Path $script:Repo 'COMMIT_EDITMSG'
    }

    AfterEach {
        Remove-Item -Path $script:Repo -Recurse -Force -ErrorAction SilentlyContinue
    }

    It '<Variant> appends a JIRA trailer for feature/PROJ-123-foo' -ForEach $script:Variants {
        Set-TestBranch -Repo $script:Repo -Branch 'feature/PROJ-123-foo'
        Set-Content -Path $script:MsgFile -Value 'Add the thing' -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile
        (Get-Content -Path $script:MsgFile -Raw) | Should -Match 'Refs: PROJ-123'
    }

    It '<Variant> does NOT tag feature/fix-123 (case-sensitive project key)' -ForEach $script:Variants {
        # Regression case: "fix" must not case-insensitively satisfy [A-Z][A-Z]+.
        Set-TestBranch -Repo $script:Repo -Branch 'feature/fix-123'
        Set-Content -Path $script:MsgFile -Value 'Fix the thing' -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile
        (Get-Content -Path $script:MsgFile -Raw) | Should -Not -Match 'Refs:'
    }

    It '<Variant> leaves skip-list branch "<Branch>" untouched' -ForEach @(
        @{ Variant = 'ps1'; Branch = 'master' }
        @{ Variant = 'sh'; Branch = 'master' }
        @{ Variant = 'ps1'; Branch = 'develop' }
        @{ Variant = 'sh'; Branch = 'develop' }
    ) {
        Set-TestBranch -Repo $script:Repo -Branch $Branch
        Set-Content -Path $script:MsgFile -Value 'Some commit' -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile
        (Get-Content -Path $script:MsgFile -Raw) | Should -Be 'Some commit'
    }

    It '<Variant> does not tag a single-letter project key (A-123)' -ForEach $script:Variants {
        # JIRA project keys are >= 2 chars; a single letter must not match.
        Set-TestBranch -Repo $script:Repo -Branch 'feature/A-123-foo'
        Set-Content -Path $script:MsgFile -Value 'Add the thing' -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile
        (Get-Content -Path $script:MsgFile -Raw) | Should -Not -Match 'Refs:'
    }

    It '<Variant> tags an ADO numeric branch feature/1234-foo' -ForEach $script:Variants {
        Set-TestBranch -Repo $script:Repo -Branch 'feature/1234-foo'
        Set-Content -Path $script:MsgFile -Value 'Add the thing' -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile
        (Get-Content -Path $script:MsgFile -Raw) | Should -Match 'Refs: AB#1234'
    }

    It '<Variant> skips merge commit source' -ForEach $script:Variants {
        Set-TestBranch -Repo $script:Repo -Branch 'feature/PROJ-123-foo'
        Set-Content -Path $script:MsgFile -Value 'Merge branch' -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source 'merge'
        (Get-Content -Path $script:MsgFile -Raw) | Should -Be 'Merge branch'
    }
}

# hooks.adoInlineWorkItem=true (set by git/gitconfig-work) puts an ADO work item in the
# subject of a `git commit -m` message, as `type(scope): [#id] text`, instead of the
# Refs: AB#id trailer. COMMIT_SOURCE is "message" for -m (and for git revert).
Describe 'prepare-commit-msg hooks, ADO work item inline (ps1 + sh)' {
    BeforeEach {
        $script:Repo = New-TestRepo
        $script:MsgFile = Join-Path $script:Repo 'COMMIT_EDITMSG'
        & git -C $script:Repo config hooks.adoInlineWorkItem true 2>&1 | Out-Null
    }

    AfterEach {
        Remove-Item -Path $script:Repo -Recurse -Force -ErrorAction SilentlyContinue
    }

    It '<Variant> rewrites "<Subject>" on <Branch> to "<Expected>"' -ForEach @(
        foreach ($v in 'ps1', 'sh')
        {
            @{ Variant = $v; Branch = 'feature/123-foo'; Subject = 'add the endpoint'; Expected = 'feat: [#123] add the endpoint' }
            @{ Variant = $v; Branch = 'feature/123-foo'; Subject = 'feat(api): add the endpoint'; Expected = 'feat(api): [#123] add the endpoint' }
            @{ Variant = $v; Branch = 'feature/123-foo'; Subject = 'refactor(db)!: drop a parameter'; Expected = 'refactor(db)!: [#123] drop a parameter' }
            @{ Variant = $v; Branch = 'feature/123-foo'; Subject = 'docs: explain the flag'; Expected = 'docs: [#123] explain the flag' }
            @{ Variant = $v; Branch = 'bugfix/123-foo'; Subject = 'handle an empty list'; Expected = 'fix: [#123] handle an empty list' }
            @{ Variant = $v; Branch = 'hotfix/123-foo'; Subject = 'handle an empty list'; Expected = 'fix: [#123] handle an empty list' }
            @{ Variant = $v; Branch = 'chore/123-foo'; Subject = 'bump tools'; Expected = 'chore: [#123] bump tools' }
            # A subject type wins over the branch prefix, and works on any branch prefix.
            @{ Variant = $v; Branch = 'users/someone/123-foo'; Subject = 'fix(api): handle an empty list'; Expected = 'fix(api): [#123] handle an empty list' }
        }
    ) {
        Set-TestBranch -Repo $script:Repo -Branch $Branch
        Set-Content -Path $script:MsgFile -Value "$Subject`n`nBody line." -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source 'message'
        (Get-Content -Path $script:MsgFile -Raw).TrimEnd() | Should -Be "$Expected`n`nBody line."
    }

    It '<Variant> moves or keeps an existing [#id]: "<Subject>" to "<Expected>"' -ForEach @(
        foreach ($v in 'ps1', 'sh')
        {
            @{ Variant = $v; Subject = '[#123] add the endpoint'; Expected = 'feat: [#123] add the endpoint' }
            @{ Variant = $v; Subject = '[#123]-feat(api): add the endpoint'; Expected = 'feat(api): [#123] add the endpoint' }
            @{ Variant = $v; Subject = '[#123] fix: handle it'; Expected = 'fix: [#123] handle it' }
            @{ Variant = $v; Subject = 'add [#123] the endpoint'; Expected = 'feat: add [#123] the endpoint' }
        }
    ) {
        Set-TestBranch -Repo $script:Repo -Branch 'feature/123-foo'
        Set-Content -Path $script:MsgFile -Value "$Subject`n`nBody line." -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source 'message'
        (Get-Content -Path $script:MsgFile -Raw).TrimEnd() | Should -Be "$Expected`n`nBody line."
    }

    It '<Variant> leaves "<Subject>" unchanged' -ForEach @(
        foreach ($v in 'ps1', 'sh')
        {
            @{ Variant = $v; Subject = 'feat(api): [#123] add the endpoint' }
            @{ Variant = $v; Subject = 'fixup! feat(api): add the endpoint' }
            @{ Variant = $v; Subject = 'squash! feat(api): add the endpoint' }
            @{ Variant = $v; Subject = 'amend! feat(api): add the endpoint' }
        }
    ) {
        Set-TestBranch -Repo $script:Repo -Branch 'feature/123-foo'
        Set-Content -Path $script:MsgFile -Value $Subject -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source 'message'
        (Get-Content -Path $script:MsgFile -Raw).TrimEnd() | Should -Be $Subject
    }

    # git passes COMMIT_SOURCE "message" for `git revert`, so the hook sees the generated
    # Revert/Reapply header as a -m message and must leave it alone.
    It '<Variant> leaves the git revert header "<Subject>" unchanged' -ForEach @(
        foreach ($v in 'ps1', 'sh')
        {
            @{ Variant = $v; Subject = 'Revert "feat(api): [#456] add the endpoint"' }
            @{ Variant = $v; Subject = 'Reapply "feat(api): [#456] add the endpoint"' }
        }
    ) {
        Set-TestBranch -Repo $script:Repo -Branch 'feature/123-foo'
        Set-Content -Path $script:MsgFile -Value "$Subject`n`nThis reverts commit abc123." -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source 'message'
        (Get-Content -Path $script:MsgFile -Raw).TrimEnd() | Should -Be "$Subject`n`nThis reverts commit abc123."
    }

    # An unknown branch prefix gives no type, so the hook must not invent one such as
    # `users:` or `dependabot:`. With no type in the subject either, it leaves the message
    # as it is (no Refs: trailer, which is not the team format) and says what to write.
    It '<Variant> leaves "<Subject>" on <Branch> unchanged and warns' -ForEach @(
        foreach ($v in 'ps1', 'sh')
        {
            @{ Variant = $v; Branch = 'users/someone/123-foo'; Prefix = 'users'; Subject = 'add the endpoint' }
            @{ Variant = $v; Branch = 'dependabot/123-foo'; Prefix = 'dependabot'; Subject = 'bump a package' }
            @{ Variant = $v; Branch = 'users/someone/123-foo'; Prefix = 'users'; Subject = '[#123] add the endpoint' }
            @{ Variant = $v; Branch = 'users/someone/123-foo'; Prefix = 'users'; Subject = 'note: not a known type' }
        }
    ) {
        Set-TestBranch -Repo $script:Repo -Branch $Branch
        Set-Content -Path $script:MsgFile -Value $Subject -NoNewline
        $output = Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source 'message' -PassThru
        (Get-Content -Path $script:MsgFile -Raw).TrimEnd() | Should -Be $Subject
        $expected = "prepare-commit-msg: branch prefix '$Prefix' is not a commit type; write the subject as type(scope): [#123] description"
        $output | Should -Be @($expected)
    }

    # An editor commit passes COMMIT_SOURCE "" (plain `git commit`) or "template"
    # (commit.template or -t). With no text in the message yet, the hook puts a subject to
    # finish above the template and comment lines.
    It '<Variant> pre-fills "<Expected>" on <Branch> for an editor commit (source "<Source>")' -ForEach @(
        foreach ($v in 'ps1', 'sh')
        {
            foreach ($source in '', 'template')
            {
                @{ Variant = $v; Source = $source; Branch = 'feature/123-foo'; Expected = 'feat: [#123] ' }
                @{ Variant = $v; Source = $source; Branch = 'bugfix/123-foo'; Expected = 'fix: [#123] ' }
                @{ Variant = $v; Source = $source; Branch = 'hotfix/123-foo'; Expected = 'fix: [#123] ' }
                @{ Variant = $v; Source = $source; Branch = 'chore/123-foo'; Expected = 'chore: [#123] ' }
                # An unknown prefix gives no type, so the line is a placeholder that the
                # commit-format check rejects until it is replaced.
                @{ Variant = $v; Source = $source; Branch = 'users/someone/123-foo'; Expected = 'type(scope): [#123] ' }
                @{ Variant = $v; Source = $source; Branch = 'dependabot/123-foo'; Expected = 'type(scope): [#123] ' }
            }
        }
    ) {
        Set-TestBranch -Repo $script:Repo -Branch $Branch
        $body = "# [ISSUE CODE]-<type>: <subject>`n`n# Blank line between title and body.`n`n# Please enter the commit message for your changes.`n"
        Set-Content -Path $script:MsgFile -Value $body -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source $Source
        Get-Content -Path $script:MsgFile -Raw | Should -Be "$Expected`n$body"
    }

    It '<Variant> pre-fills a plain git commit message, which starts with a blank line' -ForEach $script:Variants {
        Set-TestBranch -Repo $script:Repo -Branch 'feature/123-foo'
        $body = "`n# Please enter the commit message for your changes. Lines starting`n# with '#' will be ignored.`n"
        Set-Content -Path $script:MsgFile -Value $body -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile
        Get-Content -Path $script:MsgFile -Raw | Should -Be "feat: [#123] `n$body"
    }

    It '<Variant> pre-fills an empty editor message' -ForEach $script:Variants {
        Set-TestBranch -Repo $script:Repo -Branch 'feature/123-foo'
        Set-Content -Path $script:MsgFile -Value '' -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile
        Get-Content -Path $script:MsgFile -Raw | Should -Be "feat: [#123] `n"
    }

    # With commit.verbose, git writes the diff below a scissors line before the hook runs.
    # The diff is not part of the message, so it does not count as text.
    It '<Variant> pre-fills a commit.verbose message and keeps the diff below the scissors line' -ForEach $script:Variants {
        Set-TestBranch -Repo $script:Repo -Branch 'feature/123-foo'
        $body = "`n# Please enter the commit message.`n# ------------------------ >8 ------------------------`n# Do not modify or remove the line above.`ndiff --git a/a b/a`n+added line`n"
        Set-Content -Path $script:MsgFile -Value $body -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source 'template'
        Get-Content -Path $script:MsgFile -Raw | Should -Be "feat: [#123] `n$body"
    }

    It '<Variant> leaves an editor message that already has text unchanged (source "<Source>")' -ForEach @(
        foreach ($v in 'ps1', 'sh')
        {
            @{ Variant = $v; Source = ''; Message = 'add the endpoint' }
            # A `git commit -t` template with a subject, below a comment line.
            @{ Variant = $v; Source = 'template'; Message = "# a comment`nfix: [#9] from the template`n`n# more comments`n" }
            @{ Variant = $v; Source = 'template'; Message = "`n`n  body text without a subject line`n# comment`n" }
        }
    ) {
        Set-TestBranch -Repo $script:Repo -Branch 'feature/123-foo'
        Set-Content -Path $script:MsgFile -Value $Message -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source $Source
        Get-Content -Path $script:MsgFile -Raw | Should -Be $Message
    }

    # --amend, -c and -C pass "commit". Merge and squash are skipped before the branch check.
    It '<Variant> leaves a "<Source>" message unchanged' -ForEach @(
        foreach ($v in 'ps1', 'sh')
        {
            @{ Variant = $v; Source = 'commit' }
            @{ Variant = $v; Source = 'merge' }
            @{ Variant = $v; Source = 'squash' }
        }
    ) {
        Set-TestBranch -Repo $script:Repo -Branch 'feature/123-foo'
        $body = "`n# Please enter the commit message for your changes.`n"
        Set-Content -Path $script:MsgFile -Value $body -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source $Source
        Get-Content -Path $script:MsgFile -Raw | Should -Be $body
    }

    It '<Variant> leaves an empty -m message empty, so git still aborts' -ForEach $script:Variants {
        Set-TestBranch -Repo $script:Repo -Branch 'feature/123-foo'
        Set-Content -Path $script:MsgFile -Value '' -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source 'message'
        [string](Get-Content -Path $script:MsgFile -Raw) | Should -BeNullOrEmpty
    }

    It '<Variant> keeps the JIRA trailer for feature/PROJ-123-foo' -ForEach $script:Variants {
        Set-TestBranch -Repo $script:Repo -Branch 'feature/PROJ-123-foo'
        Set-Content -Path $script:MsgFile -Value 'add the endpoint' -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source 'message'
        (Get-Content -Path $script:MsgFile -Raw).TrimEnd() | Should -Be "add the endpoint`n`nRefs: PROJ-123"
    }

    It '<Variant> keeps the trailer for a -m message when the key is <Value>' -ForEach @(
        foreach ($v in 'ps1', 'sh')
        {
            @{ Variant = $v; Value = 'false' }
            @{ Variant = $v; Value = 'unset' }
        }
    ) {
        if ($Value -eq 'unset')
        {
            & git -C $script:Repo config --unset hooks.adoInlineWorkItem 2>&1 | Out-Null
        }
        else
        {
            & git -C $script:Repo config hooks.adoInlineWorkItem $Value 2>&1 | Out-Null
        }
        Set-TestBranch -Repo $script:Repo -Branch 'feature/123-foo'
        Set-Content -Path $script:MsgFile -Value 'add the endpoint' -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source 'message'
        (Get-Content -Path $script:MsgFile -Raw).TrimEnd() | Should -Be "add the endpoint`n`nRefs: AB#123"
    }

    # The personal profile: with the key off or unset, an editor commit gets no pre-filled
    # subject and still gets the Refs: trailer, right after the message text and above the
    # comment lines.
    It '<Variant> adds the trailer to an editor message (source "<Source>") when the key is <Value>' -ForEach @(
        foreach ($v in 'ps1', 'sh')
        {
            foreach ($source in '', 'template', 'commit')
            {
                @{ Variant = $v; Source = $source; Value = 'false' }
                @{ Variant = $v; Source = $source; Value = 'unset' }
            }
        }
    ) {
        if ($Value -eq 'unset')
        {
            & git -C $script:Repo config --unset hooks.adoInlineWorkItem 2>&1 | Out-Null
        }
        else
        {
            & git -C $script:Repo config hooks.adoInlineWorkItem $Value 2>&1 | Out-Null
        }
        Set-TestBranch -Repo $script:Repo -Branch 'feature/123-foo'
        Set-Content -Path $script:MsgFile -Value "add the endpoint`n`n# Please enter the commit message.`n" -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source $Source
        Get-Content -Path $script:MsgFile -Raw |
            Should -Be "add the endpoint`n`nRefs: AB#123`n`n# Please enter the commit message.`n"
    }

    It '<Variant> does not pre-fill an empty editor message when the key is off' -ForEach $script:Variants {
        & git -C $script:Repo config hooks.adoInlineWorkItem false 2>&1 | Out-Null
        Set-TestBranch -Repo $script:Repo -Branch 'feature/123-foo'
        Set-Content -Path $script:MsgFile -Value "`n# Please enter the commit message.`n" -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile
        Get-Content -Path $script:MsgFile -Raw | Should -Be "`n`nRefs: AB#123`n`n# Please enter the commit message.`n"
    }
}

# The personal profile with commit.verbose (set in git/gitconfig) and commit.template:
# git writes the template, its own comments, a scissors line and the diff before the hook
# runs, and drops everything from the scissors line down when it cleans up the message.
# The Refs: trailer must go above the scissors line and the comments, or it is lost.
Describe 'prepare-commit-msg hooks, Refs: trailer in a verbose editor message (ps1 + sh)' {
    BeforeAll {
        $script:Scissors = '# ------------------------ >8 ------------------------'
        $script:Verbose = "# Please enter the commit message for your changes.`n#`n$script:Scissors`n# Do not modify or remove the line above.`ndiff --git a/a b/a`n+Refs: AB#123 in the diff only`n"
        $script:Template = "# <type>(<scope>): <description>`n# |<----  Using a Maximum Of 50 Characters  ---->|`n`n# Blank line between subject and body.`n"

        # What git keeps of the message: the lines above the scissors line, with comments
        # and surplus blank lines removed.
        function Get-CleanMessage
        {
            param([string] $Text)
            $kept = ($Text -split "(?m)^$([regex]::Escape($script:Scissors))$", 2)[0]
            return (@($kept | & git stripspace --strip-comments) -join "`n")
        }
    }

    BeforeEach {
        $script:Repo = New-TestRepo
        $script:MsgFile = Join-Path $script:Repo 'COMMIT_EDITMSG'
        Set-TestBranch -Repo $script:Repo -Branch 'feature/123-foo'
    }

    AfterEach {
        Remove-Item -Path $script:Repo -Recurse -Force -ErrorAction SilentlyContinue
    }

    It '<Variant> puts the trailer above the comments and the scissors line (<Case>)' -ForEach @(
        foreach ($v in 'ps1', 'sh')
        {
            @{ Variant = $v; Case = 'plain git commit'; Source = ''; WithTemplate = $false }
            @{ Variant = $v; Case = 'commit.template'; Source = 'template'; WithTemplate = $true }
        }
    ) {
        $body = if ($WithTemplate) { "$script:Template`n$script:Verbose" } else { "`n$script:Verbose" }
        Set-Content -Path $script:MsgFile -Value $body -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source $Source

        $text = Get-Content -Path $script:MsgFile -Raw
        $text | Should -Be ("`n`nRefs: AB#123`n`n" + $body.TrimStart("`n"))
        # The first line stays blank for the subject.
        $text.Split("`n")[0] | Should -Be ''
        $text.IndexOf('Refs: AB#123') | Should -BeLessThan $text.IndexOf($script:Scissors)

        # The subject written on the first line, then git's cleanup, keeps the trailer.
        Get-CleanMessage -Text ('fix the parser' + $text) | Should -Be "fix the parser`n`nRefs: AB#123"
    }

    It '<Variant> puts the trailer after the message text of an amended commit' -ForEach $script:Variants {
        $body = "fix the parser`n`nA body line.`n`n$script:Verbose"
        Set-Content -Path $script:MsgFile -Value $body -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source 'commit'

        $text = Get-Content -Path $script:MsgFile -Raw
        $text | Should -Be "fix the parser`n`nA body line.`n`nRefs: AB#123`n`n$script:Verbose"
        Get-CleanMessage -Text $text | Should -Be "fix the parser`n`nA body line.`n`nRefs: AB#123"
    }

    It '<Variant> leaves a message that already has the trailer above the scissors line unchanged' -ForEach $script:Variants {
        $body = "fix the parser`n`nRefs: AB#123`n`n$script:Verbose"
        Set-Content -Path $script:MsgFile -Value $body -NoNewline
        Invoke-Hook -Variant $Variant -Repo $script:Repo -MsgFile $script:MsgFile -Source 'commit'
        Get-Content -Path $script:MsgFile -Raw | Should -Be $body
    }
}
