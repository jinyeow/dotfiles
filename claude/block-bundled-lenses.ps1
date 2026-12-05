#Requires -Version 7
# PreToolUse(Agent) hook for the factory-orchestrator agent: `code-review` starts one subagent per
# lens, and this hook denies an Agent call that carries two or more lenses. A call carries a lens
# when its prompt holds the first line of that lens's charter from
# ai-agents/skills/_shared/lenses.md or points at the charter (`lenses.md "Bugs"`), or when its
# description mentions "lens" and names the lens.
# Any other call, or a payload or lenses.md this hook cannot read, is allowed.
$ErrorActionPreference = 'Stop'

$payload = [Console]::In.ReadToEnd()
if (-not $payload) { exit 0 }
try { $call = $payload | ConvertFrom-Json } catch { exit 0 }
$prompt = [string]$call.tool_input.prompt
$description = [string]$call.tool_input.description

$sharedRel = [System.IO.Path]::Combine('..', 'ai-agents', 'skills', '_shared', 'lenses.md')
$scriptDir = $PSScriptRoot
$linkTarget = ([System.IO.FileInfo]::new($PSCommandPath)).ResolveLinkTarget($true)
if ($linkTarget)
{
    $scriptDir = [System.IO.Path]::GetDirectoryName($linkTarget.FullName)
}
$candidates = @(
    [System.IO.Path]::Combine($scriptDir, $sharedRel)
    [System.IO.Path]::Combine($HOME, '.claude', 'skills', '_shared', 'lenses.md')
)
if ($env:DOTFILES)
{
    $candidates += [System.IO.Path]::Combine($env:DOTFILES, 'ai-agents', 'skills', '_shared', 'lenses.md')
}
$lensesPath = $candidates | Where-Object { [System.IO.File]::Exists($_) } | Select-Object -First 1
if (-not $lensesPath) { exit 0 }

# Each charter is a level-3 heading between "## Always-on lenses" and "## Validation pass".
$text = [System.IO.File]::ReadAllText($lensesPath) -replace "`r`n", "`n"
$start = $text.IndexOf("`n## Always-on lenses")
$end = $text.IndexOf("`n## Validation pass")
if ($start -lt 0 -or $end -le $start) { exit 0 }
$charters = [regex]::Matches($text.Substring($start, $end - $start), '(?m)^### (\S+)\n+(\S[^\n]*)')

$flatPrompt = $prompt -replace '\s+', ' '
$carried = foreach ($charter in $charters)
{
    $name = $charter.Groups[1].Value
    $firstLine = $charter.Groups[2].Value.Trim() -replace '\s+', ' '
    $named = $description -match '(?i)\blens' -and $description -match "(?i)\b$([regex]::Escape($name))\b"
    $pointed = $flatPrompt -match "lenses\.md\W{0,4}$([regex]::Escape($name))\b"
    if ($named -or $pointed -or $flatPrompt.Contains($firstLine)) { $name }
}
$carried = @($carried)
if ($carried.Count -lt 2) { exit 0 }

@{
    hookSpecificOutput = @{
        hookEventName = 'PreToolUse'
        permissionDecision = 'deny'
        permissionDecisionReason = "Blocked: this subagent carries $($carried.Count) review lenses ($($carried -join ', ')). code-review starts one fresh subagent per lens, in every cycle. Start one subagent for each of these lenses, all in one message."
    }
} | ConvertTo-Json -Depth 5 -Compress
exit 0
