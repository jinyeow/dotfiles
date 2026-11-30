#Requires -Version 7
# PreToolUse(PowerShell) hook: block `git commit -F -` (or `--file -` / `--file=-`) that takes
# its message from a here-string written as an argument. PowerShell does not send that
# here-string to stdin. It passes it to git as one more argument, so git reads the message as
# a pathspec and the commit fails ("pathspec ... did not match any file(s) known to git").
# Reads the tool-call JSON on stdin; allows silently (exit 0, no output) unless a line holds
# `git ... commit ... -F -` and ends by opening a here-string (`@'` or `@"`), in which case it
# emits a deny decision that names the forms that work.
#
# A here-string piped into git (`@'...'@ | git commit -F -`) is allowed: its git line does not
# end with a here-string opener. Payload problems (empty, malformed, no command) fail open.
$ErrorActionPreference = 'Stop'

$payload = [Console]::In.ReadToEnd()
if (-not $payload) { exit 0 }

try { $call = $payload | ConvertFrom-Json } catch { exit 0 }

$cmd = $call.tool_input.command
if (-not $cmd) { exit 0 }

# One line: git, then commit, then a stdin message flag (-F -, -F-, --file -, --file=-), then
# the here-string opener at the end of that line. [^\n|;]* keeps every part in one pipeline
# segment, so a here-string that is piped into a later git commit does not match.
$pattern = '(?m)\bgit\b[^\n|;]*\bcommit\b[^\n|;]*?(?:\s-F\s*-|\s--file(?:=|\s+)-)(?=\s)[^\n|;]*@[''"]\s*$'
if ($cmd -match $pattern)
{
    @{
        hookSpecificOutput = @{
            hookEventName = 'PreToolUse'
            permissionDecision = 'deny'
            permissionDecisionReason = 'Blocked: PowerShell passes a here-string after `git commit -F -` ' +
            'to git as an argument, not stdin, so git reads the message as a pathspec and the commit fails. ' +
            "Use one of these forms instead: git commit -m @'...'@ ; @'...'@ | git commit -F - ; " +
            'or write the message to a file and run git commit -F <file>.'
        }
    } | ConvertTo-Json -Depth 5 -Compress
}
exit 0
