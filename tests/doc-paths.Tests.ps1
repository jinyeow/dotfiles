BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
}

Describe 'repository paths in Markdown' {
    BeforeAll {
        $repo = Split-Path $PSScriptRoot -Parent
        # Records of past layouts, not current claims.
        $historical = @('docs/adr/', 'docs/design/', 'evals/')
        # Former roots that installers still recognise to migrate old links.
        $formerRoots = @('ai-agents/shared/skills/', 'ai-agents/claude/skills/', 'ai-agents/codex/skills/',
            'ai-agents/shared/agents/')
        $topDirs = @(Get-ChildItem $repo -Directory | Where-Object Name -NotLike '.*' | Select-Object -ExpandProperty Name)
        $docs = @((git -C $repo ls-files -z '*.md') -split "`0" | Where-Object { $_ } |
                Where-Object { $doc = $_; -not ($historical | Where-Object { $doc.StartsWith($_) }) })
    }

    It 'names only paths that exist' {
        $stale = foreach ($doc in $docs)
        {
            $text = Get-Content -LiteralPath (Join-Path $repo $doc) -Raw
            $text = [regex]::Replace($text, '(?s)```.*?```', '')
            $bases = [System.Collections.Generic.List[string]]::new()
            $bases.Add($repo)
            for ($dir = Split-Path $doc -Parent; $dir; $dir = Split-Path $dir -Parent)
            {
                $bases.Add((Join-Path $repo $dir))
            }
            foreach ($m in [regex]::Matches($text, '`([A-Za-z0-9_][A-Za-z0-9_.-]*/[A-Za-z0-9_./-]*)`'))
            {
                $path = $m.Groups[1].Value
                if ($path -in $formerRoots -or $path.Split('/')[0] -notin $topDirs) { continue }
                if ($bases | Where-Object { Test-Path -LiteralPath (Join-Path $_ $path) }) { continue }
                git -C $repo check-ignore -q -- $path
                if ($LASTEXITCODE -eq 0) { continue }
                "${doc}: $path"
            }
        }
        $stale | Should -BeNullOrEmpty
    }
}
