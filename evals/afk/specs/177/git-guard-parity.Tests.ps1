#Requires -Version 7
# The Claude guard (.NET regex) and the Pi guard (JavaScript regex) must decide alike: the
# same commands go through both real guards, and each must block or allow every one the same
# way. A regex-dialect difference in a port shows up as a disagreement. The cases leave out
# the Pi-only `checkout .` and `restore .` denies.

BeforeAll {

    $repo = Split-Path $PSScriptRoot -Parent
    $script:ClaudeHook = Join-Path $repo 'claude/block-destructive-vcs.ps1'

    $piDir = Join-Path $TestDrive 'pi'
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
    results.push(Boolean(outcome && outcome.block));
}
process.stdout.write(JSON.stringify(results));
'@ | Set-Content -LiteralPath $script:PiHarness -NoNewline -Encoding utf8

    function Get-Decision
    {
        param([string] $Command)
        $payload = @{ tool_input = @{ command = $Command } } | ConvertTo-Json -Compress
        $claude = ($payload | & pwsh -NoProfile -File $script:ClaudeHook 2>&1 | Out-String) -match '"deny"'

        $commandsPath = Join-Path $TestDrive 'commands.json'
        ConvertTo-Json -InputObject @($Command) -Compress | Set-Content -LiteralPath $commandsPath -NoNewline -Encoding utf8
        $pi = (& node --experimental-strip-types --no-warnings $script:PiHarness $script:PiExtension $commandsPath | ConvertFrom-Json -NoEnumerate)[0]
        return [PSCustomObject]@{ Claude = $claude; Pi = [bool]$pi }
    }
}

Describe 'git guard parity across Claude and Pi' {
    It 'decides <Name> alike in both guards' -TestCases @(
        @{ Name = 'a status'; Command = 'git status' }
        @{ Name = 'a push'; Command = 'git push origin main' }
        @{ Name = 'a force push'; Command = 'git push --force origin main' }
        @{ Name = 'a short force push'; Command = 'git push -f origin main' }
        @{ Name = 'a lease push'; Command = 'git push --force-with-lease origin main' }
        @{ Name = 'a stash push'; Command = 'git stash push -m wip' }
        @{ Name = 'a hard reset'; Command = 'git reset --hard HEAD~1' }
        @{ Name = 'a soft reset'; Command = 'git reset --soft HEAD~1' }
        @{ Name = 'a forced clean'; Command = 'git clean -fdx' }
        @{ Name = 'a dry-run clean'; Command = 'git clean -n' }
        @{ Name = 'a force branch delete'; Command = 'git branch -D old' }
        @{ Name = 'a long force branch delete'; Command = 'git branch --delete --force old' }
        @{ Name = 'a safe branch delete'; Command = 'git branch -d old' }
        @{ Name = 'a destructive phrase in a message'; Command = 'git commit -m "we avoided a reset --hard here"' }
        @{ Name = 'a quoted flag'; Command = 'git push "--force" origin main' }
        @{ Name = 'a quoted argument before the subcommand'; Command = 'git -C "a b" reset --hard' }
        @{ Name = 'an escaped quote in a message'; Command = 'git commit -m "say \"branch -D x\" twice"' }
        @{ Name = 'an escaped carriage return in quotes'; Command = "echo `"x\`r`" ; git reset --hard ; echo `"y`"" }
        @{ Name = 'an escaped line separator in quotes'; Command = "echo `"x\`u{2028}`" ; git push --force ; echo `"y`"" }
        @{ Name = 'an escaped paragraph separator in quotes'; Command = "echo `"x\`u{2029}`" ; git clean -f ; echo `"y`"" }
    ) {
        param($Name, $Command)
        $decision = Get-Decision -Command $Command
        $decision.Pi | Should -Be $decision.Claude -Because "Pi must decide $Name as Claude does (Claude blocks: $($decision.Claude))"
    }
}
