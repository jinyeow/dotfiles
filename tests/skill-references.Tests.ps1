BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
}

Describe 'skill references in agent instructions' {
    BeforeAll {
        $repo = Split-Path $PSScriptRoot -Parent
        $skillRoots = @('ai-agents/skills', 'claude/skills', 'codex/skills', 'pi/skills', '.agents/skills', '.claude/skills')
        $known = [System.Collections.Generic.HashSet[string]]::new()
        foreach ($root in $skillRoots)
        {
            $path = Join-Path $repo $root
            if (Test-Path $path)
            {
                Get-ChildItem $path -Directory |
                    Where-Object { Test-Path (Join-Path $_.FullName 'SKILL.md') } |
                    ForEach-Object { [void]$known.Add($_.Name) }
            }
        }
        Get-ChildItem (Join-Path $repo 'claude/skills') -Recurse -File -Filter '*.md' |
            Where-Object { $_.Directory.Name -eq 'commands' } |
            ForEach-Object { [void]$known.Add($_.BaseName) }
        # Runtime built-in commands and a path that the instructions name with a leading slash.
        foreach ($name in @('agents', 'clear', 'compact', 'deep-research', 'effort', 'hooks', 'login', 'loop',
                'memory', 'model', 'security-review', 'settings', 'tmp', 'verify'))
        {
            [void]$known.Add($name)
        }

        $docs = @(foreach ($dir in @('ai-agents', 'claude', 'codex', 'pi', 'docs/agents'))
            {
                Get-ChildItem (Join-Path $repo $dir) -Recurse -File -Filter '*.md'
            }) + @(Get-ChildItem $repo -File -Filter '*.md')
    }

    It 'names only skills that exist' {
        $dangling = foreach ($doc in $docs)
        {
            $text = Get-Content -LiteralPath $doc.FullName -Raw
            $relative = [System.IO.Path]::GetRelativePath($repo, $doc.FullName)
            foreach ($m in [regex]::Matches($text, 'Skill tool with [`"]([a-z][a-z0-9-]*)[`"]'))
            {
                if (-not $known.Contains($m.Groups[1].Value)) { "${relative}: Skill tool with $($m.Groups[1].Value)" }
            }
            foreach ($m in [regex]::Matches($text, '(?m)(?:^|(?<=[\s(\[]))`/([a-z][a-z0-9-]*)(?=[` ])'))
            {
                if (-not $known.Contains($m.Groups[1].Value)) { "${relative}: /$($m.Groups[1].Value)" }
            }
            foreach ($m in [regex]::Matches($text, '\]\(([^)\s#:]*SKILL\.md)'))
            {
                if (-not (Test-Path (Join-Path $doc.DirectoryName $m.Groups[1].Value))) { "${relative}: $($m.Groups[1].Value)" }
            }
        }
        $dangling | Should -BeNullOrEmpty
    }
}
