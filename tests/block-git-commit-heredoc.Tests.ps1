#Requires -Version 7
# Behavioural tests for claude/block-git-commit-heredoc.ps1, the PreToolUse(PowerShell) deny hook
# that blocks `git commit -F -` with the message given as a here-string argument. PowerShell
# passes that here-string to git as an extra argument instead of stdin, so git reads it as a
# pathspec and the commit fails. Drives the real hook with tool-call JSON on stdin.
#
# Documented properties pinned here:
#   - `-F -`, `-F-`, `--file -` and `--file=-` followed by a here-string opener are denied
#   - the deny reason names the forms that work
#   - a here-string piped into `git commit -F -` is allowed
#   - `-m` with a here-string, and `-F <file>`, are allowed
#   - malformed/empty stdin fails open

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:RepoRoot = Split-Path $PSScriptRoot -Parent
    $script:Hook = Join-Path $script:RepoRoot 'claude/block-git-commit-heredoc.ps1'

    function Invoke-Hook
    {
        param([string] $Payload)
        return ($Payload | & pwsh -NoProfile -File $script:Hook 2>&1 | Out-String)
    }
    function Invoke-HookCmd
    {
        param([string] $Command)
        $json = @{ tool_name = 'PowerShell'; tool_input = @{ command = $Command } } | ConvertTo-Json -Compress
        return (Invoke-Hook -Payload $json)
    }
}

Describe 'claude/block-git-commit-heredoc.ps1' {
    Context 'denies a here-string passed as an argument to git commit -F -' {
        It 'denies <Name>' -TestCases @(
            @{ Name = '-F - with a single-quoted here-string'; Command = "git commit -F - @'`nfeat: x`n'@" }
            @{ Name = '-F - with a double-quoted here-string'; Command = "git commit -F - @`"`nfeat: x`n`"@" }
            @{ Name = '-F- with no space'; Command = "git commit -F- @'`nfeat: x`n'@" }
            @{ Name = '--file -'; Command = "git commit --file - @'`nfeat: x`n'@" }
            @{ Name = '--file=-'; Command = "git commit --file=- @'`nfeat: x`n'@" }
            @{ Name = 'git -C and -q before -F'; Command = "Set-Location x; git -C 'a b' commit -q -F - @'`nfeat: x`n'@ 2>&1" }
        ) {
            param($Name, $Command)
            $out = Invoke-HookCmd -Command $Command
            $out | Should -Match '"permissionDecision":"deny"'
        }

        It 'names the forms that work in the deny reason' {
            $out = Invoke-HookCmd -Command "git commit -F - @'`nfeat: x`n'@"
            $out | Should -Match 'git commit -m'
            $out | Should -Match '\| git commit -F -'
        }
    }

    Context 'allows the forms that work' {
        It 'allows <Name>' -TestCases @(
            @{ Name = 'a here-string piped into -F -'; Command = "@'`nfeat: x`n'@ | git commit -F -" }
            @{ Name = 'a variable piped into -F -'; Command = '$msg | git commit -F -' }
            @{ Name = '-m with a here-string'; Command = "git commit -m @'`nfeat: x`n'@" }
            @{ Name = '-F with a file'; Command = 'git commit -F C:\temp\msg.txt' }
            @{ Name = 'a commit with no message flag'; Command = 'git commit' }
            @{ Name = 'a here-string unrelated to git commit'; Command = "Set-Content x.txt @'`nhi`n'@" }
        ) {
            param($Name, $Command)
            $out = Invoke-HookCmd -Command $Command
            $out.Trim() | Should -BeNullOrEmpty
        }
    }

    Context 'fails open' {
        It 'allows on empty stdin' {
            (Invoke-Hook -Payload '').Trim() | Should -BeNullOrEmpty
        }
        It 'allows on malformed JSON' {
            (Invoke-Hook -Payload '{not json').Trim() | Should -BeNullOrEmpty
        }
        It 'allows when command field is absent' {
            (Invoke-Hook -Payload '{"tool_input":{}}').Trim() | Should -BeNullOrEmpty
        }
    }
}
