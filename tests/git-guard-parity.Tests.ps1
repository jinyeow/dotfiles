#Requires -Version 7
# The Claude (.NET regex), Codex (Perl regex) and Pi (JavaScript regex) git guards share one
# rules file, but each scrubs quotes and matches in its own regex dialect. This suite runs the
# same commands through all three real guards against a copy of the shared rules with every
# rule enabled for every runtime, and requires the same decision from each: the same rule, or
# allow. A dialect difference in the scrub or a pattern shows up as a disagreement.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    . (Join-Path $PSScriptRoot 'Resolve-TestBash.ps1')

    $repo = Split-Path $PSScriptRoot -Parent
    $script:Bash = Resolve-TestBash
    if (-not $script:Bash)
    {
        throw 'git-guard-parity.Tests.ps1: no usable bash found, WSL launchers excluded - install Git for Windows'
    }

    # Every rule applies to every runtime, its reason is its id, and no default-branch check.
    $rules = Get-Content -LiteralPath (Join-Path $repo 'ai-agents/_shared/destructive-git-rules.json') -Raw | ConvertFrom-Json
    foreach ($rule in $rules.rules)
    {
        $rule.runtimes = @('claude', 'codex', 'pi')
        $rule.reason = "rule:$($rule.id)"
    }
    $rules.PSObject.Properties.Remove('defaultBranchGuard')
    $rulesJson = $rules | ConvertTo-Json -Depth 10

    # Each guard finds a sibling rules file first.
    $script:ClaudeHook = Join-Path $TestDrive 'claude/block-destructive-vcs.ps1'
    $script:CodexHook = Join-Path $TestDrive 'codex/block-dangerous-git.sh'
    $piDir = Join-Path $TestDrive 'pi/extensions'
    foreach ($dir in 'claude', 'codex', 'pi')
    {
        New-Item -ItemType Directory -Path (Join-Path $TestDrive $dir) -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $TestDrive "$dir/destructive-git-rules.json") -Value $rulesJson -NoNewline -Encoding utf8
    }
    Copy-Item -LiteralPath (Join-Path $repo 'claude/block-destructive-vcs.ps1') -Destination $script:ClaudeHook
    Copy-Item -LiteralPath (Join-Path $repo 'codex/block-dangerous-git.sh') -Destination $script:CodexHook

    New-Item -ItemType Directory -Path $piDir -Force | Out-Null
    $stubDir = Join-Path $piDir 'node_modules/@earendil-works/pi-coding-agent'
    New-Item -ItemType Directory -Path $stubDir -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $stubDir 'package.json') -NoNewline -Encoding utf8 -Value '{"name":"@earendil-works/pi-coding-agent","type":"module","main":"index.js"}'
    Set-Content -LiteralPath (Join-Path $stubDir 'index.js') -NoNewline -Encoding utf8 -Value 'export function isToolCallEventType(name, event) { return event.toolName === name; }'
    Set-Content -LiteralPath (Join-Path $piDir 'package.json') -NoNewline -Encoding utf8 -Value '{"type":"module"}'
    $script:PiExtension = Join-Path $piDir 'git-guardrails.ts'
    Copy-Item -LiteralPath (Join-Path $repo 'pi/extensions/git-guardrails.ts') -Destination $script:PiExtension
    $script:PiHarness = Join-Path $piDir 'run.mjs'
    @'
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const [, , extensionPath, commandsPath] = process.argv;
const { default: register } = await import(pathToFileURL(extensionPath).href);
let handler;
register({ on: (name, fn) => { if (name === "tool_call") handler = fn; } });
const results = [];
for (const command of JSON.parse(readFileSync(commandsPath, "utf8"))) {
    const outcome = await handler({ toolName: "bash", input: { command } }, undefined);
    results.push(outcome && outcome.block ? outcome.reason : "");
}
process.stdout.write(JSON.stringify(results));
'@ | Set-Content -LiteralPath $script:PiHarness -NoNewline -Encoding utf8

    function Get-RuleId
    {
        param([string] $Text)
        if ($Text -match 'rule:([a-z-]+)') { $Matches[1] } else { 'allow' }
    }

    function Get-Decision
    {
        param([string] $Command)
        $payload = @{ tool_input = @{ command = $Command } } | ConvertTo-Json -Compress

        $claude = $payload | & pwsh -NoProfile -File $script:ClaudeHook 2>&1 | Out-String
        $codex = $payload | & $script:Bash $script:CodexHook 2>&1 | Out-String

        $commandsPath = Join-Path $TestDrive 'commands.json'
        ConvertTo-Json -InputObject @($Command) -Compress | Set-Content -LiteralPath $commandsPath -NoNewline -Encoding utf8
        $pi = (& node --experimental-strip-types --no-warnings $script:PiHarness $script:PiExtension $commandsPath | ConvertFrom-Json -NoEnumerate)[0]

        return [PSCustomObject]@{
            Claude = Get-RuleId $claude
            Codex = Get-RuleId $codex
            Pi = Get-RuleId $pi
        }
    }
}

Describe 'git guard parity across Claude, Codex and Pi' {
    It 'decides <Name> alike in all three guards' -TestCases @(
        @{ Name = 'a status'; Command = 'git status' }
        @{ Name = 'a push'; Command = 'git push origin main' }
        @{ Name = 'a force push'; Command = 'git push --force origin main' }
        @{ Name = 'a lease push'; Command = 'git push --force-with-lease origin main' }
        @{ Name = 'a refspec force push'; Command = 'git push origin +main' }
        @{ Name = 'a stash push'; Command = 'git stash push -m wip' }
        @{ Name = 'a hard reset'; Command = 'git reset --hard HEAD~1' }
        @{ Name = 'a soft reset'; Command = 'git reset --soft HEAD~1' }
        @{ Name = 'a forced clean'; Command = 'git clean -fdx' }
        @{ Name = 'a dry-run clean'; Command = 'git clean -n' }
        @{ Name = 'a force branch delete'; Command = 'git branch --delete --force old' }
        @{ Name = 'a safe branch delete'; Command = 'git branch -d old' }
        @{ Name = 'a whole-tree checkout'; Command = 'git checkout -- .' }
        @{ Name = 'a whole-tree restore'; Command = 'git restore .' }
        @{ Name = 'a destructive phrase in a message'; Command = 'git commit -m "we avoided a reset --hard here"' }
        @{ Name = 'a quoted flag'; Command = 'git push "--force" origin main' }
        @{ Name = 'a quoted argument before the subcommand'; Command = 'git -C "a b" reset --hard' }
        @{ Name = 'an escaped quote in a message'; Command = 'git commit -m "say \"branch -D x\" twice"' }
        @{ Name = 'quotes of one kind inside strings of the other'; Command = "echo 'a`"b' && git reset --hard && echo 'c`"d'" }
        @{ Name = 'an escaped carriage return in quotes'; Command = "echo `"x\`r`" ; git reset --hard ; echo `"y`"" }
        @{ Name = 'an escaped line separator in quotes'; Command = "echo `"x\`u{2028}`" ; git push --force ; echo `"y`"" }
        @{ Name = 'an escaped paragraph separator in quotes'; Command = "echo `"x\`u{2029}`" ; git clean -f ; echo `"y`"" }
    ) {
        param($Name, $Command)
        $decision = Get-Decision -Command $Command
        $decision.Codex | Should -Be $decision.Claude -Because "Codex and Claude must decide $Name alike"
        $decision.Pi | Should -Be $decision.Claude -Because "Pi and Claude must decide $Name alike"
    }

    It 'decides <Name> as <Expected> in all three guards' -TestCases @(
        @{ Name = 'apostrophes in comments around a command'; Expected = 'reset-hard'; Command = "# don't panic`ngit reset --hard HEAD~3`n# that's it" }
        @{ Name = 'a command inside bash -c'; Expected = 'reset-hard'; Command = 'bash -c "git reset --hard"' }
        @{ Name = 'a command inside sh -c'; Expected = 'clean-force'; Command = "sh -c 'git clean -fdx'" }
        @{ Name = 'a command inside eval'; Expected = 'branch-force-delete'; Command = 'eval "git branch -D old"' }
        @{ Name = 'a command sent over ssh'; Expected = 'reset-hard'; Command = 'ssh host "git reset --hard"' }
        @{ Name = 'a command substitution inside quotes'; Expected = 'clean-force'; Command = 'echo "$(git clean -fdx)"' }
        @{ Name = 'backticks inside quotes'; Expected = 'reset-hard'; Command = 'echo "`git reset --hard`"' }
        @{ Name = 'an escaped quote outside a string'; Expected = 'reset-hard'; Command = 'echo \" ; git reset --hard ; echo "x"' }
        @{ Name = 'quoted text glued to a flag'; Expected = 'reset-hard'; Command = 'git reset --"hard"' }
        @{ Name = 'a quoted subcommand'; Expected = 'reset-hard'; Command = 'git "reset" --hard' }
        @{ Name = 'a glued force flag on push'; Expected = 'push-force'; Command = 'git push --"force" origin main' }
        @{ Name = 'a digit in a push short-flag cluster'; Expected = 'push-force'; Command = 'git push -4f origin main' }
        @{ Name = 'a mirror push'; Expected = 'push-force'; Command = 'git push --mirror' }
        @{ Name = 'a redirect before the force flag'; Expected = 'push-force'; Command = 'git push 2>&1 --force origin main' }
        @{ Name = 'a line continuation before the flag'; Expected = 'reset-hard'; Command = "git reset \`n--hard" }
        @{ Name = 'ANSI-C quoting before the command'; Expected = 'reset-hard'; Command = "echo `$'it\'s' && git reset --hard && echo 'ok'" }
        @{ Name = 'a destructive phrase in a heredoc commit message'; Expected = 'allow'; Command = "git commit -m `"`$(cat <<'EOF'`nfix: avoid git reset --hard (and git push --force)`nEOF`n)`"" }
        @{ Name = 'a heredoc fed to bash'; Expected = 'reset-hard'; Command = "bash <<'EOF'`ngit reset --hard`nEOF" }
        @{ Name = 'eval of a heredoc substitution'; Expected = 'reset-hard'; Command = "eval `"`$(cat <<'EOF'`ngit reset --hard`nEOF`n)`"" }
        @{ Name = 'a path ending in a backslash before a command'; Expected = 'reset-hard'; Command = "cd C:\repo\`ngit reset --hard" }
        @{ Name = 'a substitution beside a destructive phrase in a message'; Expected = 'allow'; Command = 'git commit -m "$(date) avoid git reset --hard"' }
        @{ Name = 'a quoted message inside bash -c'; Expected = 'allow'; Command = "bash -c `"git commit -m 'avoid reset --hard'`"" }
        @{ Name = 'escaped backticks in a message'; Expected = 'allow'; Command = 'git commit -m "never run \`git reset --hard\` here"' }
        @{ Name = 'a comment naming a destructive command'; Expected = 'allow'; Command = "git status # not git reset --hard" }
        @{ Name = 'a safe command over ssh'; Expected = 'allow'; Command = 'ssh host "git status"' }
        @{ Name = 'a stash push'; Expected = 'allow'; Command = 'git stash push -m wip' }
        @{ Name = 'a quoted one-word message that says push'; Expected = 'allow'; Command = 'git commit -m "push"' }
        @{ Name = 'a stash push with a message that says push'; Expected = 'allow'; Command = 'git stash push -m "push"' }
        @{ Name = 'a bare message that says push'; Expected = 'allow'; Command = 'git commit -m push' }
        @{ Name = 'a push after -C with a quoted path'; Expected = 'push'; Command = 'git -C "a b" push origin main' }
        @{ Name = 'a push after --git-dir'; Expected = 'push'; Command = 'git --git-dir .git push' }
        @{ Name = 'a push after -c and --no-pager'; Expected = 'push'; Command = 'git --no-pager -c x=y push' }
        @{ Name = 'a push through git.exe'; Expected = 'push'; Command = 'git.exe push origin main' }
        @{ Name = 'a lease push'; Expected = 'push'; Command = 'git push --force-with-lease origin main' }
        @{ Name = 'a safe branch delete'; Expected = 'allow'; Command = 'git branch -d old' }
    ) {
        param($Name, $Expected, $Command)
        $decision = Get-Decision -Command $Command
        $decision.Claude | Should -Be $Expected -Because "Claude must decide $Name as $Expected"
        $decision.Codex | Should -Be $Expected -Because "Codex must decide $Name as $Expected"
        $decision.Pi | Should -Be $Expected -Because "Pi must decide $Name as $Expected"
    }
}
