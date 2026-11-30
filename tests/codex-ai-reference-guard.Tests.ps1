#Requires -Version 7
# Behavioural tests for codex/ai-reference-guard.sh — the Codex CLI PreToolUse hook that
# hard-blocks AI/Claude/Codex/Copilot/co-authored-by references from reaching a commit,
# PR, or Azure Boards item (issue #219, layer 4). Structured like
# codex-git-guardrails.Tests.ps1: drives the script directly with the hook's stdin JSON
# payload shape ({"tool_input":{"command":"..."}}), no live Codex CLI dependency.
#
# The script resolves its wordlist as a sibling file next to itself (mirroring the real
# ~/.codex/ai-reference-guard.sh + ~/.codex/banned-ai-terms.txt runtime layout), so these
# tests stage the script and the real wordlist (ai-agents/_shared/banned-ai-terms.txt)
# together in a temp dir rather than running the script from its repo location directly.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    . (Join-Path $PSScriptRoot 'Resolve-TestBash.ps1')

    $script:RepoRoot = Split-Path $PSScriptRoot -Parent
    $script:SourceScript = Join-Path $script:RepoRoot 'codex/ai-reference-guard.sh'
    $script:SourceWordlist = Join-Path $script:RepoRoot 'ai-agents/_shared/banned-ai-terms.txt'
    $script:Bash = Resolve-TestBash
    if (-not $script:Bash)
    {
        throw 'codex-ai-reference-guard.Tests.ps1: no usable bash found, WSL launchers excluded — install Git for Windows'
    }

    # The script scopes its whole enforcement to repos where
    # `git config --type=bool work.aiReferenceScan` is true (mirroring
    # git/templates/hooks/pre-commit — see tests/git-templates-ai-reference-hook.Tests.ps1
    # for the same pattern). Every test below runs inside a throwaway repo that sets the key
    # in its local config, so the scoping decision is exercised, not bypassed.
    $script:WorkOriginUrl = 'https://dev.azure.com/ExampleOrg/Proj/_git/Repo'
    $script:GitHubOriginUrl = 'https://github.com/jinyeow/dotfiles.git'

    function New-TestRepo
    {
        param([string] $OriginUrl, [string] $AiReferenceScan)
        $root = Join-Path ([System.IO.Path]::GetTempPath()) ('codex-ai-ref-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $root -Force | Out-Null
        & git -C $root init -q . 2>&1 | Out-Null
        & git -C $root config user.email 'test@example.invalid' 2>&1 | Out-Null
        & git -C $root config user.name 'Test' 2>&1 | Out-Null
        if ($OriginUrl)
        {
            & git -C $root remote add origin $OriginUrl 2>&1 | Out-Null
        }
        if ($AiReferenceScan)
        {
            & git -C $root config work.aiReferenceScan $AiReferenceScan 2>&1 | Out-Null
        }
        return $root
    }

    # Default cwd for every hook invocation below: a repo with the key set to true,
    # i.e. scoped IN, so the existing enforcement tests keep exercising the same
    # behavior without each one needing to pass -Repo explicitly. The unscoped repo sets
    # the key to false, so its result does not depend on this machine's global config.
    $script:ScopedRepo = New-TestRepo -OriginUrl $script:WorkOriginUrl -AiReferenceScan 'true'
    $script:UnscopedRepo = New-TestRepo -OriginUrl $script:GitHubOriginUrl -AiReferenceScan 'false'

    # Staged dir mirrors the real runtime layout: script + wordlist as siblings.
    $script:StagedDir = Join-Path ([System.IO.Path]::GetTempPath()) "codex-ai-reference-guard-$PID"
    New-Item -ItemType Directory -Path $script:StagedDir -Force | Out-Null
    Copy-Item -LiteralPath $script:SourceScript -Destination (Join-Path $script:StagedDir 'ai-reference-guard.sh') -Force
    Copy-Item -LiteralPath $script:SourceWordlist -Destination (Join-Path $script:StagedDir 'banned-ai-terms.txt') -Force
    $script:HookScript = Join-Path $script:StagedDir 'ai-reference-guard.sh'

    # Separate staged dir with the script but no sibling wordlist, for the fail-closed case.
    $script:NoWordlistDir = Join-Path ([System.IO.Path]::GetTempPath()) "codex-ai-reference-guard-nowordlist-$PID"
    New-Item -ItemType Directory -Path $script:NoWordlistDir -Force | Out-Null
    Copy-Item -LiteralPath $script:SourceScript -Destination (Join-Path $script:NoWordlistDir 'ai-reference-guard.sh') -Force
    $script:NoWordlistHookScript = Join-Path $script:NoWordlistDir 'ai-reference-guard.sh'

    function Invoke-GuardrailHook
    {
        param([string] $Command, [string] $Script = $script:HookScript, [string] $Repo = $script:ScopedRepo)
        $payload = @{ tool_input = @{ command = $Command } } | ConvertTo-Json -Compress
        Push-Location $Repo
        try
        {
            $output = $payload | & $script:Bash $Script 2>&1
        }
        finally
        {
            Pop-Location
        }
        return [PSCustomObject]@{
            ExitCode = $LASTEXITCODE
            Output = ($output -join "`n")
        }
    }

    function Invoke-GuardrailHookRawPayload
    {
        param([string] $Payload, [string] $Script = $script:HookScript, [string] $Repo = $script:ScopedRepo)
        Push-Location $Repo
        try
        {
            $output = $Payload | & $script:Bash $Script 2>&1
        }
        finally
        {
            Pop-Location
        }
        return [PSCustomObject]@{
            ExitCode = $LASTEXITCODE
            Output = ($output -join "`n")
        }
    }

    # Stub bin dir prepended to PATH so both python3 and python fail deterministically,
    # forcing the hook into its grep/sed fallback tier regardless of the host's real Python.
    $script:NoPythonStubDir = Join-Path ([System.IO.Path]::GetTempPath()) "codex-ai-reference-guard-nopython-$PID"
    New-Item -ItemType Directory -Path $script:NoPythonStubDir -Force | Out-Null
    foreach ($stubName in @('python3', 'python'))
    {
        $stubPath = Join-Path $script:NoPythonStubDir $stubName
        Set-Content -Path $stubPath -Value "#!/bin/bash`nexit 1`n" -NoNewline
        & $script:Bash -c 'chmod +x "$1"' _ ($stubPath -replace '\\', '/')
    }

    # `PATH='<windows-style path>':"$PATH"` does NOT shadow anything in Git Bash: a raw
    # `C:\...` path contains its own `:` (after the drive letter), which the colon-split
    # PATH parser treats as a separate, bogus entry, so the real python3/python stay
    # resolvable. Convert the stub dir to Git Bash's own POSIX path form (cygpath -u,
    # e.g. `/c/Users/...`) first — verified empirically that only the POSIX form actually
    # shadows `command -v python3`/`python` in this environment. On a real (non-Git-Bash)
    # bash, `$script:NoPythonStubDir` is already a native POSIX path and `cygpath` doesn't
    # exist there, so only convert on Windows.
    $script:NoPythonStubDirPosix = if ($IsWindows)
    {
        (& $script:Bash -c 'cygpath -u "$1"' _ $script:NoPythonStubDir).Trim()
    }
    else
    {
        $script:NoPythonStubDir
    }

    function Invoke-GuardrailHookNoPython
    {
        param([string] $Command, [string] $Repo = $script:ScopedRepo)
        $payload = @{ tool_input = @{ command = $Command } } | ConvertTo-Json -Compress
        Push-Location $Repo
        try
        {
            $output = $payload | & $script:Bash -c "PATH='$($script:NoPythonStubDirPosix)':`"`$PATH`" bash '$($script:HookScript)'" 2>&1
        }
        finally
        {
            Pop-Location
        }
        return [PSCustomObject]@{
            ExitCode = $LASTEXITCODE
            Output = ($output -join "`n")
        }
    }
}

AfterAll {
    foreach ($dir in @($script:StagedDir, $script:NoWordlistDir, $script:NoPythonStubDir, $script:ScopedRepo, $script:UnscopedRepo))
    {
        if ($dir -and (Test-Path -LiteralPath $dir))
        {
            Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction Ignore
        }
    }
}

Describe 'codex/ai-reference-guard.sh' {
    Context 'git commit' {
        It 'blocks git commit with a banned term' {
            $result = Invoke-GuardrailHook -Command 'git commit -m "fix bug, thanks Claude"'
            $result.ExitCode | Should -Be 2
            $result.Output | Should -Match 'BLOCKED'
        }

        It 'allows git commit without a banned term' {
            $result = Invoke-GuardrailHook -Command 'git commit -m "fix bug"'
            $result.ExitCode | Should -Be 0
        }
    }

    Context 'exempt file and folder names (the ! lines in the wordlist)' {
        It 'allows a message that names only an exempt file or folder: <Command>' -TestCases @(
            @{ Command = 'git commit -m "docs: update CLAUDE.md"' }
            @{ Command = 'git commit -m "chore: move hooks into .claude/settings.json"' }
            @{ Command = 'gh pr create --title "Read ~/.codex/config.toml" --body "Adds CLAUDE.local.md to the ignore list"' }
        ) {
            param($Command)
            $result = Invoke-GuardrailHook -Command $Command
            $result.ExitCode | Should -Be 0
        }

        It 'still blocks a banned term next to an exempt file name' {
            $result = Invoke-GuardrailHook -Command 'git commit -m "docs: Claude rewrote CLAUDE.md"'
            $result.ExitCode | Should -Be 2
        }
    }

    Context 'gh pr create / gh pr edit' {
        It 'blocks gh pr create with a Co-Authored-By trailer' {
            $result = Invoke-GuardrailHook -Command 'gh pr create --title "x" --body "Co-Authored-By: Claude <noreply@anthropic.com>"'
            $result.ExitCode | Should -Be 2
        }

        It 'allows gh pr create without a banned term' {
            $result = Invoke-GuardrailHook -Command 'gh pr create --title "x" --body "fixes the bug"'
            $result.ExitCode | Should -Be 0
        }

        It 'blocks gh pr edit with a banned term' {
            $result = Invoke-GuardrailHook -Command 'gh pr edit 42 --body "reviewed with Codex"'
            $result.ExitCode | Should -Be 2
        }

        It 'allows gh pr edit without a banned term' {
            $result = Invoke-GuardrailHook -Command 'gh pr edit 42 --body "addresses review comments"'
            $result.ExitCode | Should -Be 0
        }
    }

    Context 'az repos pr create / az repos pr update' {
        It 'blocks az repos pr create with a banned term' {
            $result = Invoke-GuardrailHook -Command 'az repos pr create --title "x" --description "built by Anthropic"'
            $result.ExitCode | Should -Be 2
        }

        It 'allows az repos pr create without a banned term' {
            $result = Invoke-GuardrailHook -Command 'az repos pr create --title "x" --description "fixes bug"'
            $result.ExitCode | Should -Be 0
        }

        It 'blocks az repos pr update with a banned term' {
            $result = Invoke-GuardrailHook -Command 'az repos pr update --id 1 --description "drafted by Claude"'
            $result.ExitCode | Should -Be 2
        }

        It 'allows az repos pr update without a banned term' {
            $result = Invoke-GuardrailHook -Command 'az repos pr update --id 1 --description "fixes bug"'
            $result.ExitCode | Should -Be 0
        }
    }

    Context 'az boards' {
        It 'blocks az boards work-item update with a banned term' {
            $result = Invoke-GuardrailHook -Command 'az boards work-item update --id 1 --fields "System.Description=drafted by Claude"'
            $result.ExitCode | Should -Be 2
        }

        It 'allows az boards work-item update without a banned term' {
            $result = Invoke-GuardrailHook -Command 'az boards work-item update --id 1 --fields "System.Description=fixes bug"'
            $result.ExitCode | Should -Be 0
        }
    }

    Context 'az devops invoke' {
        It 'blocks az devops invoke with a banned term' {
            # The wordlist scan is scoped to message-bearing argument VALUES (finding 1),
            # not the whole command, so the banned term must sit in a scanned flag's
            # value (--route-parameters here) rather than a trailing shell comment —
            # a comment is never sent anywhere by the command itself.
            $result = Invoke-GuardrailHook -Command 'az devops invoke --area wit --resource workitems --route-parameters "comment=Co-Authored-By: Claude" --http-method PATCH --in-file body.json'
            $result.ExitCode | Should -Be 2
        }

        It 'allows az devops invoke without a banned term' {
            $result = Invoke-GuardrailHook -Command 'az devops invoke --area wit --resource workitems --route-parameters id=1 --http-method PATCH --in-file body.json'
            $result.ExitCode | Should -Be 0
        }
    }

    Context '--no-verify / -n bypass (unconditional, no wordlist match required)' {
        It 'blocks git commit --no-verify' {
            $result = Invoke-GuardrailHook -Command 'git commit -m "fix bug" --no-verify'
            $result.ExitCode | Should -Be 2
            $result.Output | Should -Match 'BLOCKED'
        }

        It 'blocks git commit -n' {
            $result = Invoke-GuardrailHook -Command 'git commit -m "fix bug" -n'
            $result.ExitCode | Should -Be 2
        }

        It 'blocks git push --no-verify' {
            $result = Invoke-GuardrailHook -Command 'git push --no-verify origin main'
            $result.ExitCode | Should -Be 2
        }

        It 'blocks SKIP_AI_REFERENCE_SCAN=1 git commit' {
            $result = Invoke-GuardrailHook -Command 'SKIP_AI_REFERENCE_SCAN=1 git commit -m "fix bug"'
            $result.ExitCode | Should -Be 2
        }

        It 'blocks SKIP_GITLEAKS=1 git commit' {
            $result = Invoke-GuardrailHook -Command 'SKIP_GITLEAKS=1 git commit -m "fix bug"'
            $result.ExitCode | Should -Be 2
        }

        It 'allows git commit without --no-verify or -n' {
            $result = Invoke-GuardrailHook -Command 'git commit -m "fix bug"'
            $result.ExitCode | Should -Be 0
        }

        It 'allows git push without --no-verify' {
            $result = Invoke-GuardrailHook -Command 'git push origin main'
            $result.ExitCode | Should -Be 0
        }

        It 'allows a chained command where -n belongs to a different subcommand, not commit' {
            $result = Invoke-GuardrailHook -Command 'git commit -m "fix bug" && git log -n 1'
            $result.ExitCode | Should -Be 0
        }

        It 'allows git push -n (dry-run, not a --no-verify bypass)' {
            $result = Invoke-GuardrailHook -Command 'git push -n origin main'
            $result.ExitCode | Should -Be 0
        }
    }

    Context 'SKIP_AI_REFERENCE_SCAN/SKIP_GITLEAKS quoted-value evasion (finding 5)' {
        It 'blocks SKIP_GITLEAKS with a single-quoted 1 value' {
            $result = Invoke-GuardrailHook -Command "SKIP_GITLEAKS='1' git commit -m ""fix bug"""
            $result.ExitCode | Should -Be 2
        }

        It 'blocks SKIP_AI_REFERENCE_SCAN with a double-quoted 1 value' {
            $result = Invoke-GuardrailHook -Command 'SKIP_AI_REFERENCE_SCAN="1" git commit -m "fix bug"'
            $result.ExitCode | Should -Be 2
        }

        It 'blocks SKIP_GITLEAKS=1 chained after a separator' {
            $result = Invoke-GuardrailHook -Command 'echo hi && SKIP_GITLEAKS=1 git commit -m "fix bug"'
            $result.ExitCode | Should -Be 2
        }

        It 'does not over-match SKIP_GITLEAKS mentioned mid-string in unrelated prose' {
            $result = Invoke-GuardrailHook -Command 'git commit -m "note: SKIP_GITLEAKS=1 was documented here"'
            $result.ExitCode | Should -Be 0
        }
    }

    Context 'repo-scoping by work.aiReferenceScan' {
        It 'blocks a banned term when the key is true, whatever the remote: <Name>' -TestCases @(
            @{ Name = 'work HTTPS remote'; OriginUrl = 'https://dev.azure.com/ExampleOrg/Proj/_git/Repo' }
            @{ Name = 'GitHub remote'; OriginUrl = 'https://github.com/jinyeow/dotfiles.git' }
            @{ Name = 'no remote'; OriginUrl = $null }
        ) {
            param($Name, $OriginUrl)
            $repo = New-TestRepo -OriginUrl $OriginUrl -AiReferenceScan 'true'
            try
            {
                $result = Invoke-GuardrailHook -Command 'git commit -m "thanks Claude for the help"' -Repo $repo
                $result.ExitCode | Should -Be 2
            }
            finally
            {
                Remove-Item -LiteralPath $repo -Recurse -Force
            }
        }

        It 'allows a banned term in a work-remote repo when the key is false' {
            $repo = New-TestRepo -OriginUrl $script:WorkOriginUrl -AiReferenceScan 'false'
            try
            {
                $result = Invoke-GuardrailHook -Command 'git commit -m "thanks Claude for the help"' -Repo $repo
                $result.ExitCode | Should -Be 0
            }
            finally
            {
                Remove-Item -LiteralPath $repo -Recurse -Force
            }
        }

        It 'allows --no-verify in a repo whose key is false (out of scope)' {
            $result = Invoke-GuardrailHook -Command 'git commit -m "fix bug" --no-verify' -Repo $script:UnscopedRepo
            $result.ExitCode | Should -Be 0
        }

        It 'allows SKIP_GITLEAKS=1 in a repo whose key is false (out of scope)' {
            $result = Invoke-GuardrailHook -Command 'SKIP_GITLEAKS=1 git commit -m "fix bug"' -Repo $script:UnscopedRepo
            $result.ExitCode | Should -Be 0
        }

        It 'allows a banned term in a work-remote repo when the key is unset (fails open)' {
            # Isolate from the developer's global and system config, which may set the key.
            $repo = New-TestRepo -OriginUrl $script:WorkOriginUrl
            $emptyGlobal = Join-Path $TestDrive 'empty-gitconfig'
            Set-Content -Path $emptyGlobal -Value '' -NoNewline
            $savedGlobal = $env:GIT_CONFIG_GLOBAL
            $savedNoSystem = $env:GIT_CONFIG_NOSYSTEM
            try
            {
                $env:GIT_CONFIG_GLOBAL = $emptyGlobal
                $env:GIT_CONFIG_NOSYSTEM = '1'
                $result = Invoke-GuardrailHook -Command 'git commit -m "thanks Claude for the help"' -Repo $repo
            }
            finally
            {
                $env:GIT_CONFIG_GLOBAL = $savedGlobal
                $env:GIT_CONFIG_NOSYSTEM = $savedNoSystem
                Remove-Item -LiteralPath $repo -Recurse -Force -ErrorAction SilentlyContinue
            }
            $result.ExitCode | Should -Be 0
        }

        It 'still blocks a banned term in a scoped-in repo (sanity check)' {
            $result = Invoke-GuardrailHook -Command 'git commit -m "thanks Claude for the help"' -Repo $script:ScopedRepo
            $result.ExitCode | Should -Be 2
        }
    }

    Context 'newly-recognized message-bearing flags (finding 2)' {
        It 'blocks az boards work-item update --discussion with a banned term' {
            $result = Invoke-GuardrailHook -Command 'az boards work-item update --id 1 --discussion "Reviewed by Codex"'
            $result.ExitCode | Should -Be 2
        }

        It 'blocks az boards work-item comment add --text with a banned term' {
            $result = Invoke-GuardrailHook -Command 'az boards work-item comment add --id 1 --text "Co-Authored-By: Claude"'
            $result.ExitCode | Should -Be 2
        }

        It 'blocks az devops invoke --query-parameters with a banned term' {
            $result = Invoke-GuardrailHook -Command 'az devops invoke --area wit --resource workitems --query-parameters text="thanks Claude" --http-method PATCH'
            $result.ExitCode | Should -Be 2
        }

        It 'blocks az pipelines create --description with a banned term' {
            $result = Invoke-GuardrailHook -Command 'az pipelines create --name x --description "Generated with Claude"'
            $result.ExitCode | Should -Be 2
        }

        It 'blocks git commit -am with a banned term' {
            $result = Invoke-GuardrailHook -Command 'git commit -am "thanks Claude"'
            $result.ExitCode | Should -Be 2
        }

        It 'allows git commit -am without a banned term' {
            $result = Invoke-GuardrailHook -Command 'git commit -am "fix bug"'
            $result.ExitCode | Should -Be 0
        }

        It 'blocks gh pr create -t/-b short flags with a banned term' {
            $result = Invoke-GuardrailHook -Command 'gh pr create -t "Fix" -b "Generated with Claude"'
            $result.ExitCode | Should -Be 2
        }

        It 'allows gh pr create -t/-b short flags without a banned term' {
            $result = Invoke-GuardrailHook -Command 'gh pr create -t "Fix" -b "fixes the bug"'
            $result.ExitCode | Should -Be 0
        }

        It 'blocks gh pr edit -t/-b short flags with a banned term' {
            $result = Invoke-GuardrailHook -Command 'gh pr edit 42 -b "Generated with Claude"'
            $result.ExitCode | Should -Be 2
        }

        It 'does not treat -t/-b as message-bearing outside gh pr create/edit' {
            # -t/-b mean something else for other commands (e.g. az's own flags); a banned
            # term after a bare -t/-b outside gh pr create/edit must not be scanned.
            $result = Invoke-GuardrailHook -Command 'git commit -m "fix bug" -t "mentions Claude"'
            $result.ExitCode | Should -Be 0
        }
    }

    Context 'multiline -m message (finding 3 follow-up)' {
        It 'blocks a multiline -m message carrying the banned term on a later line' {
            $rawPayload = '{"tool_input":{"command":"git commit -m \"feat: x\n\nCo-Authored-By: Claude\""}}'
            $result = Invoke-GuardrailHookRawPayload -Payload $rawPayload
            $result.ExitCode | Should -Be 2
        }
    }

    Context 'prose mentioning a banned term in an unrelated command' {
        It 'allows a non-commit/PR/board command that merely mentions Claude' {
            $result = Invoke-GuardrailHook -Command 'echo "ask claude about this later"'
            $result.ExitCode | Should -Be 0
        }

        It 'allows git status even when it mentions a banned term' {
            $result = Invoke-GuardrailHook -Command 'git status # asked Claude for help understanding this'
            $result.ExitCode | Should -Be 0
        }
    }

    Context 'missing wordlist (fail closed)' {
        It 'blocks with exit 2 when the sibling wordlist file is missing (scoped-in repo)' {
            $result = Invoke-GuardrailHook -Command 'git commit -m "fix bug"' -Script $script:NoWordlistHookScript
            $result.ExitCode | Should -Be 2
            $result.Output | Should -Match 'BLOCKED'
        }

        It 'allows even with a missing wordlist when the repo is out of scope' {
            $result = Invoke-GuardrailHook -Command 'git commit -m "fix bug"' -Script $script:NoWordlistHookScript -Repo $script:UnscopedRepo
            $result.ExitCode | Should -Be 0
        }
    }

    Context 'malformed / empty payload (fail open)' {
        It 'allows an empty payload object' {
            $result = Invoke-GuardrailHookRawPayload -Payload '{}'
            $result.ExitCode | Should -Be 0
        }

        It 'allows a payload with tool_input but no command' {
            $result = Invoke-GuardrailHookRawPayload -Payload '{"tool_input":{}}'
            $result.ExitCode | Should -Be 0
        }

        It 'allows unparseable, non-JSON input' {
            $result = Invoke-GuardrailHookRawPayload -Payload 'not json at all'
            $result.ExitCode | Should -Be 0
        }
    }

    Context 'grep/sed fallback tier (python unavailable)' {
        It 'blocks git commit with a banned term via the fallback extraction' {
            $result = Invoke-GuardrailHookNoPython -Command 'git commit -m "fix bug, thanks Claude"'
            $result.ExitCode | Should -Be 2
        }

        It 'allows git commit without a banned term via the fallback extraction' {
            $result = Invoke-GuardrailHookNoPython -Command 'git commit -m "fix bug"'
            $result.ExitCode | Should -Be 0
        }

        It 'blocks git commit --no-verify via the fallback extraction' {
            $result = Invoke-GuardrailHookNoPython -Command 'git commit -m "fix bug" --no-verify'
            $result.ExitCode | Should -Be 2
        }

        It 'proves the PATH stub actually shadows python3/python (sanity check for the tier below)' {
            # If this ever stops holding (e.g. the stub-shadow trick breaks again on a
            # different host), the two tests below would silently pass via the real
            # python tier instead of the grep/sed fallback they are named for.
            $probe = "PATH='$($script:NoPythonStubDirPosix)':`"`$PATH`" bash -c 'command -v python3; command -v python'"
            $resolved = & $script:Bash -c $probe 2>&1
            $resolved | Should -Match ([regex]::Escape($script:NoPythonStubDirPosix))
            $resolved | Should -Not -Match 'WindowsApps|Python3\d\d'
        }

        # Finding 3 regression: the fallback tier's naive `[^"]*`-based JSON "command"
        # extraction stopped at the FIRST literal `"` — including one that is only a
        # JSON-escaped `\"` inside the bash command's own double-quoted -m message — so
        # a message with an internal escaped quote was silently truncated before the
        # banned term, and the scan passed even though the term was present. Bypasses
        # Invoke-GuardrailHookNoPython's JSON-building `ConvertTo-Json` (which would
        # re-encode away the exact escaping shape under test) and drives the fallback
        # tier with a literal, hand-built JSON payload instead, so this test is robust
        # regardless of whether the PATH-shadow trick above holds on a given host.
        It 'blocks (via the fallback tier) a double-quoted -m message with an internal escaped quote and a banned term' {
            $rawPayload = '{"tool_input":{"command":"git commit -m \"she said \\\"hi\\\" and thanks Claude\""}}'
            $probeCommand = "PATH='$($script:NoPythonStubDirPosix)':`"`$PATH`" bash '$($script:HookScript)'"
            Push-Location $script:ScopedRepo
            try
            {
                $output = $rawPayload | & $script:Bash -c $probeCommand 2>&1
            }
            finally
            {
                Pop-Location
            }
            $LASTEXITCODE | Should -Be 2
            ($output -join "`n") | Should -Match 'BLOCKED'
        }
    }

    Context 'clustered short-flag -n evasion (cycle-3 finding 1)' {
        It 'blocks git commit -nm (clustered no-verify + message short flags)' {
            $result = Invoke-GuardrailHook -Command 'git commit -nm "Generated with Claude"'
            $result.ExitCode | Should -Be 2
            $result.Output | Should -Match 'BLOCKED'
        }
    }

    Context '-C repo-scoping to the git command target, not the hook cwd (cycle-3 finding 2)' {
        It 'blocks git -C <path> commit --no-verify run from an unscoped (key false) cwd' {
            $result = Invoke-GuardrailHook -Command "git -C $($script:ScopedRepo) commit --no-verify -m ""Generated with Claude""" -Repo $script:UnscopedRepo
            $result.ExitCode | Should -Be 2
        }

        It 'allows git -C <path> commit pointed at an unscoped repo, run from a scoped cwd' {
            $result = Invoke-GuardrailHook -Command "git -C $($script:UnscopedRepo) commit -m ""thanks Claude""" -Repo $script:ScopedRepo
            $result.ExitCode | Should -Be 0
        }

        It 'blocks git --no-pager -C PATH commit (a global flag before -C) run from an unscoped cwd' {
            $result = Invoke-GuardrailHook -Command "git --no-pager -C $($script:ScopedRepo) commit -m ""Generated with Claude""" -Repo $script:UnscopedRepo
            $result.ExitCode | Should -Be 2
        }

        It 'blocks git -C PARENT -C child commit when only the nested child repo is scoped in' {
            # git applies every -C in order, each relative to the previous one, so the target
            # is <parent>/child. The parent sets the key to false; only the child sets it true.
            $parent = New-TestRepo -AiReferenceScan 'false'
            $child = Join-Path $parent 'child'
            New-Item -ItemType Directory -Path $child -Force | Out-Null
            & git -C $child init -q . 2>&1 | Out-Null
            & git -C $child config work.aiReferenceScan true 2>&1 | Out-Null
            try
            {
                $result = Invoke-GuardrailHook -Command "git -C $parent -C child commit -m ""Generated with Claude""" -Repo $script:UnscopedRepo
                $result.ExitCode | Should -Be 2
            }
            finally
            {
                Remove-Item -LiteralPath $parent -Recurse -Force
            }
        }

        It 'blocks <Name> run from a scoped cwd (an unrelated -C is ignored)' -TestCases @(
            @{ Name = 'grep -C 3 before git commit'; Prefix = 'grep -C 3 x file' }
            @{ Name = 'an earlier git -C UNSCOPED status'; Prefix = 'git -C {0} status' }
        ) {
            param($Name, $Prefix)
            $command = ($Prefix -f $script:UnscopedRepo) + ' && git commit -m "Generated with Claude"'
            $result = Invoke-GuardrailHook -Command $command -Repo $script:ScopedRepo
            $result.ExitCode | Should -Be 2
        }

        It 'blocks <Name> run from an unscoped cwd' -TestCases @(
            @{ Name = 'git status&&git -C SCOPED commit (operator touching words)'; Template = 'git status&&git -C {0} commit -m "Generated with Claude"' }
            @{ Name = 'git status;git -C SCOPED commit (operator touching words)'; Template = 'git status;git -C {0} commit -m "Generated with Claude"' }
            @{ Name = 'git --git-dir=SCOPED/.git commit'; Template = 'git --git-dir={0}/.git commit -m "Generated with Claude"' }
            @{ Name = 'git --git-dir SCOPED/.git commit (separated value)'; Template = 'git --git-dir {0}/.git commit -m "Generated with Claude"' }
            @{ Name = 'git --git-dir="SCOPED/.git" --work-tree="SCOPED" commit'; Template = 'git --git-dir="{0}/.git" --work-tree="{0}" commit -m "Generated with Claude"' }
            @{ Name = 'git --git-dir "SCOPED/.git" --work-tree "SCOPED" commit (separated values)'; Template = 'git --git-dir "{0}/.git" --work-tree "{0}" commit -m "Generated with Claude"' }
        ) {
            param($Name, $Template)
            $result = Invoke-GuardrailHook -Command ($Template -f $script:ScopedRepo) -Repo $script:UnscopedRepo
            $result.ExitCode | Should -Be 2
        }

        It 'keeps -C and the retargeting options in order (git -C PARENT <Options> commit targets PARENT/child)' -TestCases @(
            @{ Options = '--git-dir=child/.git' }
            @{ Options = '--work-tree=child --git-dir=child/.git' }
        ) {
            param($Options)
            $parent = New-TestRepo -AiReferenceScan 'false'
            $child = Join-Path $parent 'child'
            New-Item -ItemType Directory -Path $child -Force | Out-Null
            & git -C $child init -q . 2>&1 | Out-Null
            & git -C $child config work.aiReferenceScan true 2>&1 | Out-Null
            try
            {
                $result = Invoke-GuardrailHook -Command "git -C $parent $Options commit -m ""Generated with Claude""" -Repo $script:UnscopedRepo
                $result.ExitCode | Should -Be 2
            }
            finally
            {
                Remove-Item -LiteralPath $parent -Recurse -Force
            }
        }

        It 'joins quoted and bare fragments of a target value: <Name>' -TestCases @(
            @{ Name = 'git -C "PARENT/"child commit'; Template = 'git -C "{0}/"child commit -m "Generated with Claude"' }
            @{ Name = 'git --git-dir="PARENT/child"/.git commit'; Template = 'git --git-dir="{0}/child"/.git commit -m "Generated with Claude"' }
        ) {
            param($Name, $Template)
            # Only the nested child repo is scoped in, so the guard blocks only when the joined
            # value (PARENT/child) is what reaches the lookup.
            $parent = New-TestRepo -AiReferenceScan 'false'
            $child = Join-Path $parent 'child'
            New-Item -ItemType Directory -Path $child -Force | Out-Null
            & git -C $child init -q . 2>&1 | Out-Null
            & git -C $child config work.aiReferenceScan true 2>&1 | Out-Null
            try
            {
                $result = Invoke-GuardrailHook -Command ($Template -f ($parent -replace '\\', '/')) -Repo $script:UnscopedRepo
                $result.ExitCode | Should -Be 2
            }
            finally
            {
                Remove-Item -LiteralPath $parent -Recurse -Force
            }
        }

        It 'still blocks git -C ''SCOPED WITH SPACE'' commit (a fully single-quoted path with a space)' {
            $repo = Join-Path ([System.IO.Path]::GetTempPath()) ('codex-ai-ref space ' + [guid]::NewGuid())
            New-Item -ItemType Directory -Path $repo -Force | Out-Null
            & git -C $repo init -q . 2>&1 | Out-Null
            & git -C $repo config work.aiReferenceScan true 2>&1 | Out-Null
            try
            {
                $result = Invoke-GuardrailHook -Command "git -C '$($repo -replace '\\', '/')' commit -m ""Generated with Claude""" -Repo $script:UnscopedRepo
                $result.ExitCode | Should -Be 2
            }
            finally
            {
                Remove-Item -LiteralPath $repo -Recurse -Force
            }
        }

        It 'allows git --git-dir=UNSCOPED/.git --work-tree=UNSCOPED commit run from a scoped cwd (the forwarded target wins)' {
            $command = "git --git-dir=$($script:UnscopedRepo)/.git --work-tree=$($script:UnscopedRepo) commit -m ""Generated with Claude"""
            $result = Invoke-GuardrailHook -Command $command -Repo $script:ScopedRepo
            $result.ExitCode | Should -Be 0
        }
    }

    Context 'newline-chained commands (cycle-3 finding 3)' {
        It 'blocks a newline-chained SKIP_AI_REFERENCE_SCAN=1 git commit' {
            $rawPayload = '{"tool_input":{"command":"true\nSKIP_AI_REFERENCE_SCAN=1 git commit -m \"clean\""}}'
            $result = Invoke-GuardrailHookRawPayload -Payload $rawPayload
            $result.ExitCode | Should -Be 2
        }

        It 'allows a newline-chained git commit followed by git log -n 1 (regression: no false positive)' {
            $rawPayload = '{"tool_input":{"command":"git commit -m \"fix\"\ngit log -n 1"}}'
            $result = Invoke-GuardrailHookRawPayload -Payload $rawPayload
            $result.ExitCode | Should -Be 0
        }
    }

    Context 'multi-value key=value pairs after --fields/--route-parameters/--query-parameters (cycle-3 finding 4)' {
        It 'blocks a banned term in the second key=value pair after --fields' {
            $result = Invoke-GuardrailHook -Command 'az boards work-item update --fields System.Title=ok "System.Description=Thanks Claude"'
            $result.ExitCode | Should -Be 2
        }

        It 'allows --fields with multiple clean key=value pairs' {
            $result = Invoke-GuardrailHook -Command 'az boards work-item update --fields System.Title=ok System.State=Active'
            $result.ExitCode | Should -Be 0
        }
    }

    Context 'wordlist scan scoped to message-bearing argument values (finding 1)' {
        It 'allows staging/committing this very script without self-blocking on the path' {
            # `\bCodex\b` (word-boundary bounded) matches the literal word inside the
            # path segment `codex/ai-reference-guard.sh` when the wordlist is scanned
            # against the whole command instead of just the -m content.
            $result = Invoke-GuardrailHook -Command 'git add codex/ai-reference-guard.sh && git commit -m "clean message"'
            $result.ExitCode | Should -Be 0
        }

        It 'allows staging/committing claude/settings.json without self-blocking on the path' {
            $result = Invoke-GuardrailHook -Command 'git add claude/settings.json && git commit -m "clean message"'
            $result.ExitCode | Should -Be 0
        }

        It 'still blocks a genuinely banned term inside the actual -m content alongside a clean path' {
            $result = Invoke-GuardrailHook -Command 'git add codex/ai-reference-guard.sh && git commit -m "thanks Claude for the help"'
            $result.ExitCode | Should -Be 2
        }

        It 'still blocks a banned term inside az boards --fields value content' {
            $result = Invoke-GuardrailHook -Command 'az boards work-item update --id 1 --fields "System.Description=drafted by Claude"'
            $result.ExitCode | Should -Be 2
        }

        It 'still blocks a banned term inside az devops invoke --route-parameters value content' {
            $result = Invoke-GuardrailHook -Command 'az devops invoke --area wit --resource workitems --route-parameters "comment=thanks Claude" --http-method PATCH --in-file body.json'
            $result.ExitCode | Should -Be 2
        }
    }
}
