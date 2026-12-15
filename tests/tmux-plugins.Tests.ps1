#Requires -Version 7
# Behavioural tests for tmux/plugins.sh, the pinned tmux plugin loader that tmux.conf runs.
# Each case runs the script through bash with no reachable tmux server, so its messages go to
# stderr.

. (Join-Path $PSScriptRoot 'Resolve-TestBash.ps1')
$script:HasBash = [bool](Resolve-TestBash)

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    . (Join-Path $PSScriptRoot 'Resolve-TestBash.ps1')
    $script:TestBash = Resolve-TestBash
    $script:RepoRoot = Split-Path $PSScriptRoot -Parent
    $script:PluginsSh = Join-Path $script:RepoRoot 'tmux/plugins.sh'
}

Describe 'tmux/plugins.sh' -Skip:(-not $script:HasBash) {
    It 'pins every plugin to a full commit SHA' {
        $content = Get-Content -LiteralPath $script:PluginsSh -Raw
        $block = [regex]::Match($content, '(?ms)^plugins=\(\r?\n(.*?)^\)').Groups[1].Value
        $specs = @($block -split '\r?\n' | Where-Object { $_.Trim() })

        $specs.Count | Should -BeGreaterThan 0
        foreach ($spec in $specs)
        {
            $spec | Should -Match '^\s*"\S+\s+[\w.-]+/[\w.-]+\s+[0-9a-f]{40}\s+\S+\.tmux"$'
        }
    }

    It 'exits 0 with a message when git is missing' {
        $out = & $script:TestBash -c 'unset TMUX; PATH=/nonexistent "$BASH" "$1" 2>&1' _ $script:PluginsSh | Out-String

        $LASTEXITCODE | Should -Be 0
        $out | Should -Match 'plugins\.sh: git not found; tmux plugins not loaded'
    }

    It 'skips each plugin it cannot fetch and still exits 0' {
        $script = @'
unset TMUX
d=$(mktemp -d)
printf '#!/bin/sh\nexit 1\n' > "$d/git"
chmod +x "$d/git"
PATH="$d:$PATH" TMUX_TMPDIR="$d" TMUX_PLUGIN_DIR="$d/plugins" "$BASH" "$1" 2>&1
rc=$?
rm -rf "$d"
exit $rc
'@
        $out = & $script:TestBash -c $script _ $script:PluginsSh | Out-String

        $LASTEXITCODE | Should -Be 0
        $skipped = [regex]::Matches($out, 'could not check out \S+@[0-9a-f]{12}; skipped')
        $skipped.Count | Should -Be 8
        $out | Should -Match 'catppuccin/tmux@32d0a8d95d56; skipped'
    }
}
