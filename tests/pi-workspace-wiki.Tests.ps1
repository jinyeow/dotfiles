#Requires -Version 7
# Behavioural tests for pi/extensions/workspace-wiki.ts (issue #218): the Pi extension that,
# once per session, finds the workspace's Home Repo wiki through brains.json and injects the
# planning rule from ai-agents/AGENTS.d/workspace-wiki.md. Pi does not load the global
# ai-agents/AGENTS.md, so this is how the rule reaches Pi.
#
# The extension's only package import is type-only, so node's built-in type stripping runs it
# directly (same approach as pi-project-brain-autoload.Tests.ps1). PI_WORKSPACE_WIKI_BRAINS_FILE
# and PI_WORKSPACE_WIKI_RULE point it at fixtures instead of this machine's real brains.json.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:RepoRoot = Split-Path $PSScriptRoot -Parent
    $script:ExtensionFile = Join-Path $script:RepoRoot 'pi/extensions/workspace-wiki.ts'
    $script:RuleSource = Join-Path $script:RepoRoot 'ai-agents/AGENTS.d/workspace-wiki.md'

    $script:Harness = Join-Path $TestDrive 'run-workspace-wiki.mjs'
    @'
import { pathToFileURL } from "node:url";

const [, , extensionPath, cwd] = process.argv;
const mod = (await import(pathToFileURL(extensionPath).href)).default;

const handlers = {};
mod({ on: (event, handler) => { (handlers[event] ??= []).push(handler); } });

const beforeAgentStart = handlers.before_agent_start?.[0];
const sessionStart = handlers.session_start?.[0];
const call = () => beforeAgentStart({ type: "before_agent_start" }, { cwd });

const result1 = (await call()) ?? null;
const result2 = (await call()) ?? null;
if (sessionStart) {
    await sessionStart({ type: "session_start", reason: "new" }, { cwd });
}
const result3 = (await call()) ?? null;

process.stdout.write(JSON.stringify({ sessionStartRegistered: Boolean(sessionStart), result1, result2, result3 }));
'@ | Set-Content -Path $script:Harness -NoNewline -Encoding utf8

    $script:FixtureRule = Join-Path $TestDrive 'fixture-rule.md'
    Set-Content -LiteralPath $script:FixtureRule -Value '# Fixture wiki rule' -NoNewline -Encoding utf8

    # A workspace with a Home Repo wiki: <scope>/gateroom/{brain,wiki/index.md}.
    function New-Workspace
    {
        param([string] $Name, [switch] $NoIndex, [string] $BrainPath)

        $scope = Join-Path $TestDrive $Name
        New-Item -ItemType Directory -Path (Join-Path $scope 'gateroom/brain') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $scope 'gateroom/wiki') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $scope 'repo-a') -Force | Out-Null
        if (-not $NoIndex)
        {
            Set-Content -LiteralPath (Join-Path $scope 'gateroom/wiki/index.md') -Value '# Index' -Encoding utf8
        }
        $path = if ($BrainPath) { $BrainPath } else { Join-Path $scope 'gateroom/brain' }
        return [pscustomobject]@{ Scope = $scope; Path = $path }
    }

    function Set-Brains
    {
        param([object[]] $Entries)

        $file = Join-Path $TestDrive ('brains-' + [guid]::NewGuid() + '.json')
        @{ version = 1; brains = @($Entries | ForEach-Object { @{ scope = $_.Scope; path = $_.Path } }) } |
            ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $file -Encoding utf8
        return $file
    }

    function Invoke-WorkspaceWiki
    {
        param([string] $Cwd, [string] $BrainsFile, [string] $RuleFile = $script:FixtureRule)

        $env:PI_WORKSPACE_WIKI_BRAINS_FILE = $BrainsFile
        if ($RuleFile) { $env:PI_WORKSPACE_WIKI_RULE = $RuleFile }
        try
        {
            $output = & node --experimental-strip-types $script:Harness $script:ExtensionFile $Cwd
            if ($LASTEXITCODE -ne 0)
            {
                throw "node harness failed (exit $LASTEXITCODE): $output"
            }
            return ($output | ConvertFrom-Json)
        }
        finally
        {
            Clear-Item Env:\PI_WORKSPACE_WIKI_BRAINS_FILE -ErrorAction SilentlyContinue
            Clear-Item Env:\PI_WORKSPACE_WIKI_RULE -ErrorAction SilentlyContinue
        }
    }
}

Describe 'pi/extensions/workspace-wiki.ts (issue #218)' {
    It 'injects the wiki path and the rule when cwd is in a workspace with a Home Repo wiki' {
        $ws = New-Workspace -Name 'ws-match'
        $brains = Set-Brains @($ws)

        $r = Invoke-WorkspaceWiki -Cwd (Join-Path $ws.Scope 'repo-a') -BrainsFile $brains

        $r.result1.message.customType | Should -Be 'workspace-wiki'
        $r.result1.message.content | Should -Match ([regex]::Escape(((Join-Path $ws.Scope 'gateroom/wiki') -replace '\\', '/')))
        $r.result1.message.content | Should -Match '# Fixture wiki rule'
    }

    It 'injects once per session, and again after a new session_start' {
        $ws = New-Workspace -Name 'ws-once'
        $brains = Set-Brains @($ws)

        $r = Invoke-WorkspaceWiki -Cwd $ws.Scope -BrainsFile $brains

        $r.result1 | Should -Not -BeNullOrEmpty
        $r.result2 | Should -BeNullOrEmpty
        $r.sessionStartRegistered | Should -BeTrue
        $r.result3.message.customType | Should -Be 'workspace-wiki'
    }

    It 'uses the entry with the longest matching scope' {
        $outer = New-Workspace -Name 'ws-outer' -NoIndex
        $inner = New-Workspace -Name 'ws-outer/nested'
        $brains = Set-Brains @($outer, $inner)

        $r = Invoke-WorkspaceWiki -Cwd (Join-Path $inner.Scope 'repo-a') -BrainsFile $brains

        $r.result1.message.content | Should -Match ([regex]::Escape(((Join-Path $inner.Scope 'gateroom/wiki') -replace '\\', '/')))
    }

    It 'matches a brains.json written with backslashes and a trailing separator' {
        $ws = New-Workspace -Name 'ws-backslash'
        $entry = [pscustomobject]@{ Scope = ($ws.Scope -replace '/', '\') + '\'; Path = ($ws.Path -replace '/', '\') }
        $brains = Set-Brains @($entry)

        $r = Invoke-WorkspaceWiki -Cwd (Join-Path $ws.Scope 'repo-a') -BrainsFile $brains

        $r.result1.message.customType | Should -Be 'workspace-wiki'
    }

    It 'injects nothing when the brain is not a Home Repo brain' {
        $ws = New-Workspace -Name 'ws-plain-brain' -BrainPath (Join-Path $TestDrive 'ws-plain-brain/brain')
        $brains = Set-Brains @($ws)

        (Invoke-WorkspaceWiki -Cwd $ws.Scope -BrainsFile $brains).result1 | Should -BeNullOrEmpty
    }

    It 'injects nothing when the wiki has no index.md' {
        $ws = New-Workspace -Name 'ws-no-index' -NoIndex
        $brains = Set-Brains @($ws)

        (Invoke-WorkspaceWiki -Cwd $ws.Scope -BrainsFile $brains).result1 | Should -BeNullOrEmpty
    }

    It 'injects nothing when cwd is outside every scope' {
        $ws = New-Workspace -Name 'ws-elsewhere'
        $brains = Set-Brains @($ws)

        (Invoke-WorkspaceWiki -Cwd (Join-Path $TestDrive 'ws-elsewhere-sibling') -BrainsFile $brains).result1 | Should -BeNullOrEmpty
    }

    It 'injects nothing when brains.json is missing or malformed' {
        $missing = Join-Path $TestDrive 'no-such-brains.json'
        $malformed = Join-Path $TestDrive 'malformed-brains.json'
        Set-Content -LiteralPath $malformed -Value '{ not json' -Encoding utf8

        (Invoke-WorkspaceWiki -Cwd $TestDrive -BrainsFile $missing).result1 | Should -BeNullOrEmpty
        (Invoke-WorkspaceWiki -Cwd $TestDrive -BrainsFile $malformed).result1 | Should -BeNullOrEmpty
    }

    It 'injects nothing when the rule file cannot be read' {
        $ws = New-Workspace -Name 'ws-no-rule'
        $brains = Set-Brains @($ws)

        (Invoke-WorkspaceWiki -Cwd $ws.Scope -BrainsFile $brains -RuleFile (Join-Path $TestDrive 'no-such-rule.md')).result1 |
            Should -BeNullOrEmpty
    }

    It 'reads the shared AGENTS.d rule by default' {
        $ws = New-Workspace -Name 'ws-default-rule'
        $brains = Set-Brains @($ws)
        $firstLine = (Get-Content -LiteralPath $script:RuleSource -TotalCount 1)

        $r = Invoke-WorkspaceWiki -Cwd $ws.Scope -BrainsFile $brains -RuleFile ''

        $r.result1.message.content | Should -Match ([regex]::Escape($firstLine))
    }
}
