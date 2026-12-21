BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
}

Describe 'agent skill source layout' {
    BeforeAll {
        $repo = Split-Path $PSScriptRoot -Parent
        $portable = Join-Path $repo 'ai-agents/skills'
        $portableSupport = Join-Path $repo 'ai-agents/_shared'
        $claude = Join-Path $repo 'claude/skills'
        $codex = Join-Path $repo 'codex/skills'
        $pi = Join-Path $repo 'pi/skills'
        $agents = Join-Path $repo 'ai-agents/agents'
    }

    It 'has the approved current source directories and no superseded trees' {
        foreach ($path in @($portable, $portableSupport, $claude, $codex, $pi, $agents))
        {
            Test-Path $path | Should -BeTrue
        }
        foreach ($path in @('ai-agents/shared/skills', 'ai-agents/claude/skills', 'ai-agents/codex/skills'))
        {
            Test-Path (Join-Path $repo $path) | Should -BeFalse
        }
    }

    It 'classifies every current skill in exactly one runtime source area' {
        $ownership = Get-Content (Join-Path $repo 'ai-agents/SKILL-OWNERSHIP.md') -Raw
        $portableNames = @(Get-ChildItem $portable -Directory | Select-Object -ExpandProperty Name)
        $claudeNames = @(Get-ChildItem $claude -Directory | Select-Object -ExpandProperty Name)
        $codexNames = @(Get-ChildItem $codex -Directory | Select-Object -ExpandProperty Name)
        $piNames = @(Get-ChildItem $pi -Directory | Select-Object -ExpandProperty Name)
        $ownership | Should -Match '## Portable \(`ai-agents/skills/`\)'
        $ownership | Should -Match '## Claude-native \(`claude/skills/`\)'
        $ownership | Should -Match '## Codex-native \(`codex/skills/`\)'
        $ownership | Should -Match '## Pi-native \(`pi/skills/`\)'
        $portableNames.Count | Should -BeGreaterThan 0
        $claudeNames.Count | Should -BeGreaterThan 0
        (@($portableNames + $claudeNames + $codexNames + $piNames) | Sort-Object -Unique).Count |
            Should -Be (@($portableNames + $claudeNames + $codexNames + $piNames).Count)
    }

    It 'stores custom agents in the canonical agent source area' {
        Test-Path $agents | Should -BeTrue
        @(Get-ChildItem $agents -File -Filter '*.md').Count | Should -BeGreaterThan 0
        Test-Path (Join-Path $repo 'ai-agents/shared/agents') | Should -BeFalse
        Test-Path (Join-Path $repo 'claude/agents') | Should -BeFalse
    }

    It 'keeps portable skills and support free of prohibited Claude-only source references' {
        $hits = Get-ChildItem $portable, $portableSupport -Recurse -File |
            Select-String -Pattern 'ai-agents/(shared|claude|codex)/skills'
        $hits | Should -BeNullOrEmpty
    }

    It 'owns the council skill only in the portable source area' {
        Test-Path (Join-Path $portable 'council/SKILL.md') | Should -BeTrue
        Test-Path (Join-Path $claude 'council') | Should -BeFalse
        Test-Path (Join-Path $codex 'council') | Should -BeFalse
        Test-Path (Join-Path $pi 'council') | Should -BeFalse
    }

    It 'keeps the review-support contract portable-projected only' {
        # #115: lenses.md / findings-schema.md / review-rubric.md / reviewer-models.md live at
        # the portable ai-agents/skills/_shared/ (projected with the review skills below) — the
        # Claude-scoped claude/skills/_shared/ no longer exists. ai-agents/_shared/ (no `skills/`
        # segment) holds only the hooks' data (banned-ai-terms.txt, destructive-git-rules.json); the stale review-contract
        # copy that used to sit beside it is gone and must not come back.
        $portableSkillsShared = Join-Path $portable '_shared'
        foreach ($name in @('lenses.md', 'findings-schema.md', 'review-rubric.md', 'reviewer-models.md', 'review-comments.md'))
        {
            Test-Path (Join-Path $portableSkillsShared $name) | Should -BeTrue
        }
        foreach ($name in @('lenses.md', 'findings-schema.md', 'review-rubric.md'))
        {
            Test-Path (Join-Path $portableSupport $name) | Should -BeFalse
        }
        Test-Path (Join-Path $portableSkillsShared 'SKILL.md') | Should -BeFalse
        Test-Path (Join-Path $portableSupport 'SKILL.md') | Should -BeFalse
        Test-Path (Join-Path $claude '_shared') | Should -BeFalse
    }

    It 'defines runtime-neutral council contracts' {
        $council = Join-Path $portable 'council'
        $content = Get-Content (Join-Path $council 'SKILL.md') -Raw
        Test-Path (Join-Path $council 'references/critic-contract.md') | Should -BeTrue
        Test-Path (Join-Path $council 'references/chair-contract.md') | Should -BeTrue
        Test-Path (Join-Path $council 'references/codex-charter.md') | Should -BeTrue
        $content | Should -Match 'default mode is \*\*quick\*\*'
        $content | Should -Match 'call cap of \*\*12\*\*'
        $content | Should -Not -Match 'ai-agents/(shared|claude)/skills|\.claude/council|mcp__|Opus|Sonnet|Fable'
    }

    It 'does not retain obsolete flat council agents' {
        Test-Path (Join-Path $repo 'ai-agents/agents/council-critic.md') | Should -BeFalse
        Test-Path (Join-Path $repo 'ai-agents/agents/council-chair.md') | Should -BeFalse
    }
}

Describe 'review skills' {
    BeforeAll {
        $repo = Split-Path $PSScriptRoot -Parent
        $claudeSkills = Join-Path $repo 'claude/skills'
        $portableSkills = Join-Path $repo 'ai-agents/skills'
        $codeReview = Get-Content (Join-Path $portableSkills 'code-review/SKILL.md') -Raw
        $loop = Get-Content (Join-Path $portableSkills 'refine-until-ready/SKILL.md') -Raw
        $fixFindings = Get-Content (Join-Path $portableSkills 'fix-findings/SKILL.md') -Raw
        $lenses = Get-Content (Join-Path $portableSkills '_shared/lenses.md') -Raw
        $rubric = Get-Content (Join-Path $portableSkills '_shared/review-rubric.md') -Raw
        $schema = Get-Content (Join-Path $portableSkills '_shared/findings-schema.md') -Raw
        $reviewerModels = Get-Content (Join-Path $portableSkills '_shared/reviewer-models.md') -Raw
        $claudeAdapter = Get-Content (Join-Path $repo 'claude/CLAUDE.md') -Raw
    }

    It 'owns code-review, refine-until-ready, and fix-findings as portable skills' {
        foreach ($name in @('code-review', 'refine-until-ready', 'fix-findings'))
        {
            Test-Path (Join-Path $portableSkills "$name/SKILL.md") | Should -BeTrue
            Test-Path (Join-Path $portableSkills "$name/agents/openai.yaml") | Should -BeTrue
            Test-Path (Join-Path $claudeSkills $name) | Should -BeFalse
        }
        Get-Content (Join-Path $repo 'ai-agents/SKILL-OWNERSHIP.md') -Raw | Should -Match '`refine-until-ready`'
    }

    It 'names the upstream code-review commit and links the shared contracts' {
        $codeReview | Should -Match '(?s)^---\s*\nname:\s*code-review\s*\n'
        $codeReview | Should -Match ([regex]::Escape('mattpocock/skills `code-review` at commit `6f7f783`'))
        foreach ($contract in @('lenses.md', 'review-rubric.md', 'findings-schema.md'))
        {
            $codeReview | Should -Match ([regex]::Escape("../_shared/$contract"))
        }
    }

    It 'validates every finding and reports what was not covered' {
        $codeReview | Should -Match 'validation subagent'
        $codeReview | Should -Match 'not_reproduced'
        $codeReview | Should -Match 'Not covered'
        $codeReview | Should -Match 'Ready to merge'
        $codeReview | Should -Match 'Not ready: N blocking findings'
    }

    It 'rates severity as likelihood x impact with a blocking rule' {
        foreach ($row in @('| HIGH | HIGH | HIGH | MED |', '| MED | HIGH | MED | LOW |', '| LOW | MED | LOW | LOW |'))
        {
            $rubric | Should -Match ([regex]::Escape($row))
        }
        $rubric | Should -Match 'blocking'
        $rubric | Should -Match 'Do not flag'
        $rubric | Should -Not -MatchExactly 'CLEANUP'
    }

    It 'validates each finding from a neutral claim with four verdicts, keeping unverifiable ones' {
        $validation = [regex]::Match($lenses, '(?s)## Validation pass\s*\n(.*)').Groups[1].Value
        foreach ($verdict in @('CONFIRMED', 'PARTIAL', 'REFUTED', 'UNVERIFIABLE'))
        {
            $validation | Should -MatchExactly $verdict
            $codeReview | Should -MatchExactly $verdict
        }
        $validation | Should -Match 'Failure scenario'
        $validation | Should -Match 'Leave out the lens''s likelihood, impact, severity'
        $validation | Should -Match 'how many raised it'
        $validation | Should -Match 'corrected'
        $validation | Should -Match 'read-only\s+commands'
        $codeReview | Should -Match 'list them under Not covered'
        foreach ($token in @('`validation_verdict`', '`reported_location`', '`unverified`'))
        {
            $schema | Should -Match ([regex]::Escape($token))
        }
    }

    It 'separates blocking from severity with named blocking criteria and dispositions' {
        $rubric | Should -Match 'Severity and blocking are separate'
        foreach ($criterion in @('severity', 'health', 'scope', 'spec', 'convention', 'untested-logic', 'mode-parameter'))
        {
            $rubric | Should -Match ([regex]::Escape("| ``$criterion`` |"))
        }
        foreach ($disposition in @('blocking', 'deferred', 'note'))
        {
            $rubric | Should -Match ([regex]::Escape("- ``$disposition``:"))
        }
        $rubric | Should -Match 'always LOW'
        $schema | Should -Match ([regex]::Escape('`blocking_criterion`'))
        $schema | Should -Match ([regex]::Escape('`disposition`'))
        $schema | Should -Match 'true when `origin` is `introduced` and `blocking_criterion` is not `none`'
    }

    It 'adds the conditional Pipelines and Docs lenses and the acceptance-criteria checklist' {
        foreach ($lens in @('pipelines', 'docs'))
        {
            $lenses | Should -Match ([regex]::Escape("| ``$lens`` | on trigger |"))
            $schema | Should -Match ([regex]::Escape("``$lens``"))
        }
        $lenses | Should -Match '### Pipelines'
        $lenses | Should -Match '### Docs'
        $lenses | Should -Match 'after merge'
        $codeReview | Should -Match 'Others'' PR mode'
        $codeReview | Should -Match 'Record the call, never the conclusion'
        $codeReview | Should -Match 'merged tree'
    }

    It 'enforces the scope, comment and health gates' {
        $lenses | Should -Match ([regex]::Escape('| `scope` | always |'))
        $lenses | Should -Match ([regex]::Escape('| `comments` | on trigger |'))
        foreach ($lens in @('scope', 'comments'))
        {
            $schema | Should -Match ([regex]::Escape("``$lens``"))
        }
        $rubric | Should -Match 'Comments \(gate K\)'
        $rubric | Should -Match 'Workarounds'
        $rubric | Should -Match 'A finding blocks only with evidence'
        $codeReview | Should -Match 'blocking criterion `health`'
        $codeReview | Should -Match 'Ready to merge with comments'
    }

    It 'defines the posted comment format as Conventional Comments with no internal ids' {
        $comments = Get-Content (Join-Path $portableSkills '_shared/review-comments.md') -Raw
        foreach ($label in @('**issue (blocking):**', '**issue (non-blocking):**', '**suggestion (non-blocking):**'))
        {
            $comments | Should -Match ([regex]::Escape($label))
        }
        $comments | Should -Match 'conventionalcomments\.org'
        $comments | Should -Match '<Severity> risk:'
        $comments | Should -Match 'finding IDs, fingerprints'
        $comments | Should -Match 'Use full URLs only'
        $comments | Should -Match 'Links to local files'
        $comments | Should -Match 'any\s+reference to AI'
    }

    It 'escalates sensitive and multi-part claims to the stronger reviewer model' {
        $reviewerModels | Should -Match 'Escalation to `opus`'
        $reviewerModels | Should -Match 'RBAC'
        $reviewerModels | Should -Match 'multi-part claim'
        $reviewerModels | Should -Match 'tie-break'
    }

    It 'gives the named smell baseline to the Standards lens' {
        $standardsCharter = [regex]::Match($lenses, '(?s)### Standards\s*\n(.*?)\n### ').Groups[1].Value
        $standardsCharter | Should -Match 'smell baseline'
        $standardsCharter | Should -Match 'judgement call'
        $rubric | Should -Match 'Named smell baseline'
        $rubric | Should -Match 'Refused Bequest'
    }

    It 'records likelihood, impact, and the fixer and loop statuses in the findings schema' {
        foreach ($token in @('`likelihood`', '`impact`', '`blocking`', '`validated`', '`rejected`', '`parked`', '`reviewed_range`', '`fix_lines_added`'))
        {
            $schema | Should -Match ([regex]::Escape($token))
        }
        $schema | Should -Not -Match 'adversarial_verified'
        $schema | Should -Not -Match '`confidence`'
    }

    It 'checks each finding before fixing and keeps fixes minimal' {
        $fixFindings | Should -Match 'Check before fixing'
        $fixFindings | Should -Match '`rejected`'
        $fixFindings | Should -Match 'Minimal fix'
        $fixFindings | Should -Match 'needs redesign'
    }

    It 'bounds refine-until-ready with a cap of 5 and scope, size budget, and oscillation rails' {
        $loop | Should -Match '(?s)^---\s*\nname:\s*refine-until-ready\s*\n'
        $loop | Should -Match ([regex]::Escape('--cap 5'))
        $loop | Should -Match 'default 5'
        foreach ($rail in @('scope', 'size budget', 'reappearance', 'oscillation', 'no progress'))
        {
            $loop | Should -Match "\|\s*$rail\s*\|"
        }
        $loop | Should -Not -Match ([regex]::Escape('--reviewers'))
        $loop | Should -Not -Match ([regex]::Escape('--floor'))
    }

    It 'centralizes the fixer model pin at _shared/reviewer-models.md and points every dispatching doc at it' {
        # Canonical home carries the literal policy.
        $reviewerModels | Should -Match 'Fixer pin'
        $reviewerModels | Should -Match 'Default: `sonnet`'
        $reviewerModels | Should -Match '`opus` for a hard'
        $reviewerModels | Should -Not -Match 'Opus 4\.8'
        $reviewerModels | Should -Match 'Never `fable`|never `fable`'
        $reviewerModels | Should -Not -Match ([regex]::Escape('--reviewers'))

        # Every dispatching doc points at the canonical home instead of restating the pin.
        foreach ($content in @($loop, $fixFindings))
        {
            $content | Should -Match ([regex]::Escape('_shared/reviewer-models.md'))
            $content | Should -Match 'Fixer pin'
            $content | Should -Not -Match 'Opus 4\.8'
        }
        $claudeAdapter | Should -Match ([regex]::Escape('ai-agents/skills/_shared/reviewer-models.md'))
        $claudeAdapter | Should -Match 'Fixer pin'
        $claudeAdapter | Should -Not -Match 'Opus 4\.8'
    }

    It 'sets the Codex sandbox and approval policy per call in reviewer-models.md' {
        $reviewerModels | Should -Match ([regex]::Escape('-c approval_policy=never'))
        $reviewerModels | Should -Match ([regex]::Escape('--sandbox read-only'))
        $codeReview | Should -Match ([regex]::Escape('../_shared/reviewer-models.md'))
    }

    It 'records refine-until-ready in the routing and standing-consent surfaces' {
        Get-Content (Join-Path $portableSkills 'router/SKILL.md') -Raw | Should -Match 'refine-until-ready'
        Get-Content (Join-Path $repo 'claude/CLAUDE.md') -Raw | Should -Match 'refine-until-ready'
        Get-Content (Join-Path $repo 'claude/README.md') -Raw | Should -Match 'refine-until-ready'
        Get-Content (Join-Path $repo 'README.md') -Raw | Should -Match 'refine-until-ready'
    }
}

Describe 'techdebt skill' {
    BeforeAll {
        $repo = Split-Path $PSScriptRoot -Parent
        $skillDir = Join-Path $repo 'ai-agents/skills/techdebt'
        $skillPath = Join-Path $skillDir 'SKILL.md'
        $techdebt = Get-Content $skillPath -Raw
    }

    It 'exists under the portable skill source area' {
        Test-Path $skillPath | Should -BeTrue
    }

    It 'carries frontmatter with a name and a description that names its boundary' {
        $techdebt | Should -Match '(?s)^---\s*\nname:\s*techdebt\s*\n'
        $description = [regex]::Match($techdebt, '(?s)description:\s*(.*?)\s*\n---').Groups[1].Value
        $description | Should -Not -BeNullOrEmpty
        $description | Should -Match 'improve-codebase-architecture'
    }

    It 'points to TOOLS.md and the file resolves with a tool-evidence label per category, stated once' {
        $techdebt | Should -Match ([regex]::Escape('[TOOLS.md](TOOLS.md)'))
        $toolsPath = Join-Path $skillDir 'TOOLS.md'
        Test-Path $toolsPath | Should -BeTrue
        $tools = Get-Content $toolsPath -Raw
        foreach ($label in @('tool-backed', 'grep-native', 'skip when absent'))
        {
            $tools | Should -Match ([regex]::Escape($label))
        }
        # category-level policy (what counts as debt, what to verify) lives once in SKILL.md;
        # TOOLS.md carries only stack-command mappings, not a restated copy of the rule
        $tools | Should -Not -Match 'not a security review'
        $tools | Should -Not -Match 'genuinely duplicated business logic'
    }

    It 'skips categories with no available stack tool instead of approximating with grep' {
        $techdebt | Should -Match 'skipped'
        $techdebt | Should -Match 'Not assessed'
    }

    It 'hands off approved findings to to-change-plan rather than drafting tickets itself' {
        $techdebt | Should -Match ([regex]::Escape('../to-change-plan/SKILL.md'))
        Test-Path (Join-Path $repo 'ai-agents/skills/to-change-plan/SKILL.md') | Should -BeTrue
        $techdebt | Should -Match 'Pass only the findings the user approves'
    }
}

Describe 'to-pullrequest skill' {
    BeforeAll {
        $repo = Split-Path $PSScriptRoot -Parent
        $skillPath = Join-Path $repo 'ai-agents/skills/to-pullrequest/SKILL.md'
        $toPullrequest = Get-Content $skillPath -Raw
    }

    It 'exists under the portable skill source area' {
        Test-Path $skillPath | Should -BeTrue
    }

    It 'auto-fires on pull-request phrasing and carries explicit negative triggers' {
        $description = [regex]::Match($toPullrequest, '(?s)description:\s*"(.*?)"\s*\n').Groups[1].Value
        $description | Should -Match 'open a PR'
        $description | Should -Match 'create a pull request'
        $description | Should -Match 'NOT for reviewing an existing PR'
        $description | Should -Match 'NOT for merging'
    }

    It 'routes the drafted title/body through write before calling gh or az' {
        $toPullrequest | Should -Match 'the `write` skill'
        $toPullrequest | Should -Match ([regex]::Escape('gh pr create'))
        $toPullrequest | Should -Match ([regex]::Escape('az repos pr create'))
    }

    It 'implements the branch guard, dirty-tree guard, and draft-vs-ready step' {
        $toPullrequest | Should -Match 'Branch guard'
        $toPullrequest | Should -Match 'Git worktrees'
        $toPullrequest | Should -Match 'Dirty-tree guard'
        $toPullrequest | Should -Match 'Draft vs ready'
        $toPullrequest | Should -Match ([regex]::Escape('--draft'))
    }

    It 'passes the PR body by temp file, never inline' {
        $toPullrequest | Should -Match ([regex]::Escape('--body-file'))
        $toPullrequest | Should -Not -Match '--body\s+"[^"]*\n'
    }

    It 'links GitHub issues via body text and Azure DevOps work items via the --work-items flag' {
        $toPullrequest | Should -Match 'Fixes #N'
        $toPullrequest | Should -Match 'Closes #N'
        $toPullrequest | Should -Match ([regex]::Escape('--work-items'))
    }

    It 'drafts a body from BODY-TEMPLATE.md when the repository has no PR template' {
        $toPullrequest | Should -Match ([regex]::Escape('[BODY-TEMPLATE.md](BODY-TEMPLATE.md)'))
        $template = Get-Content (Join-Path (Split-Path $skillPath -Parent) 'BODY-TEMPLATE.md') -Raw
        foreach ($section in @('## Summary', '## Evidence', '## Merge Danger'))
        {
            $template | Should -Match ([regex]::Escape($section))
        }
        $template | Should -Match 'Dex Horthy'
    }

    It 'declares CI/merge-gate readiness, review-thread resolution, and auto-complete out of scope' {
        $toPullrequest | Should -Match 'out of scope'
        $toPullrequest | Should -Match 'CI/merge-gate'
        $toPullrequest | Should -Match 'auto-complete'
    }
}

Describe 'pr-review skill' {
    BeforeAll {
        $repo = Split-Path $PSScriptRoot -Parent
        $skillDir = Join-Path $repo 'ai-agents/skills/pr-review'
        $prReview = Get-Content (Join-Path $skillDir 'SKILL.md') -Raw
        $voteSection = [regex]::Match($prReview, '(?s)### 8\. Vote, only on request\s*\n(.*?)\n## ').Groups[1].Value
    }

    It 'is a portable skill that replaces the Azure DevOps-only review skill everywhere' {
        $prReview | Should -Match '(?s)^---\s*\nname:\s*pr-review\s*\n'
        Test-Path (Join-Path $skillDir 'agents/openai.yaml') | Should -BeTrue
        Test-Path (Join-Path $repo 'ai-agents/skills/review-ado-pr') | Should -BeFalse
        Get-Content (Join-Path $repo 'ai-agents/skills/router/SKILL.md') -Raw | Should -Match '/pr-review'
        Get-Content (Join-Path $repo 'README.md') -Raw | Should -Match '\| `pr-review` \|'
    }

    It 'runs code-review in others'' PR mode and posts with the shared comment format' {
        $prReview | Should -Match 'Run `code-review` in others'' PR mode'
        $prReview | Should -Match ([regex]::Escape('../_shared/review-comments.md'))
    }

    It 'posts only after the user''s explicit go-ahead in this invocation' {
        $prReview | Should -Match 'Post nothing until the user gives an explicit go-ahead in this\s+invocation'
        $prReview | Should -Match 'An approval from an earlier run, or\s+for a different PR, does not count'
        $prReview | Should -Match 'Deferred follow-up work items, only when the user asks for them'
    }

    It 'votes only when the user explicitly asks, after confirming, with no REST fallback' {
        $voteSection | Should -Not -BeNullOrEmpty
        $voteSection | Should -Match 'Never vote unless the user explicitly asks for a vote in this invocation'
        $voteSection | Should -Match 'confirm before\s+casting it'
        $voteSection | Should -Match ([regex]::Escape('az repos pr set-vote'))
        $voteSection | Should -Match 'no REST fallback'
        $prReview | Should -Not -Match '(?i)auto-approve|approves? the PR when nothing blocks'
    }

    It 'keeps live Azure reads opt-in, with no secret-returning reads by default' {
        $liveChecks = Join-Path $skillDir 'references/ado-live-checks.md'
        Test-Path $liveChecks | Should -BeTrue
        $prReview | Should -Match 'Live Azure and Azure DevOps reads are off by default'
        $live = Get-Content $liveChecks -Raw
        $live | Should -Match 'Load this file only when the user opts in'
        $live | Should -Match '## Never, unless the user names the exact call'
        $live | Should -Match 'Reads that return secrets'
    }

    It 'reads machine-local values from git config and ships no environment-specific values' {
        foreach ($key in @('work.adoOrgUrl', 'work.adoProject', 'prReview.reportDir', 'prReview.cloneRoot', 'prReview.deferralParentId', 'prReview.workItemType', 'prReview.conventionSource'))
        {
            $prReview | Should -Match ([regex]::Escape("``$key``"))
        }
        $prReview | Should -Match ([regex]::Escape('~/.gitconfig.local'))
        $hits = Get-ChildItem $skillDir -Recurse -File |
            Select-String -Pattern '(?<![A-Za-z0-9_])[A-Za-z]:[\\/]+[A-Za-z]', '/Users/', '@[A-Za-z0-9-]+\.[A-Za-z]{2,}'
        $hits | Should -BeNullOrEmpty
    }

    It 'ships its scripts without tests, which live in tests/' {
        foreach ($name in @('AdoRest.ps1', 'Post-PrThreads.ps1', 'New-DeferredWorkItem.ps1', 'Add-WorkItemComments.ps1'))
        {
            Test-Path (Join-Path $skillDir "scripts/$name") | Should -BeTrue
        }
        @(Get-ChildItem $skillDir -Recurse -Filter '*.Tests.ps1').Count | Should -Be 0
        Test-Path (Join-Path $PSScriptRoot 'pr-review-scripts.Tests.ps1') | Should -BeTrue
    }
}

Describe 'spec approval gate' {
    BeforeAll {
        $script:GateSkills = Join-Path (Split-Path $PSScriptRoot -Parent) 'ai-agents/skills'
    }

    It 'publishes a spec with no ready-for-agent label' {
        Get-Content (Join-Path $script:GateSkills 'formalize-spec/SKILL.md') -Raw |
            Should -Match 'with no triage label: `ready-for-agent` is the approval to build'
    }

    It 'adds ready-for-agent in critique-spec only on the user''s yes' {
        Get-Content (Join-Path $script:GateSkills 'critique-spec/SKILL.md') -Raw |
            Should -Match '(?s)### 5\. Ask for approval.*On their yes, add the `ready-for-agent` label'
    }
}

Describe 'session-start banner (claude/settings.json)' {
    # -Skip is evaluated at discovery, before BeforeAll runs, so resolve bash here as well.
    . (Join-Path $PSScriptRoot 'Resolve-TestBash.ps1')
    $script:BannerHasBash = [bool](Resolve-TestBash)

    BeforeAll {
        . (Join-Path $PSScriptRoot 'Resolve-TestBash.ps1')
        $script:BannerBash = Resolve-TestBash
        $repo = Split-Path $PSScriptRoot -Parent
        $script:BannerRepo = $repo
        $settings = Get-Content (Join-Path $repo 'claude/settings.json') -Raw | ConvertFrom-Json
        $script:BannerGroups = @($settings.hooks.SessionStart | Where-Object { $_.matcher -eq 'startup' })
    }

    It 'has one startup-only SessionStart entry' {
        $script:BannerGroups.Count | Should -Be 1
    }

    It 'prints only a systemMessage, so the banner reaches the user and not the model context' -Skip:(-not $script:BannerHasBash) {
        $command = $script:BannerGroups[0].hooks[0].command
        $out = & $script:BannerBash -c $command | Out-String
        $json = $out | ConvertFrom-Json
        @($json.PSObject.Properties.Name) | Should -Be @('systemMessage')
        $json.systemMessage | Should -Match '/i-have-adhd'
        $json.systemMessage | Should -Match 'factory-orchestrator'
        $json.systemMessage | Should -Match ([regex]::Escape('docs/agents/software-factory.md'))
        $json.systemMessage | Should -Match 'ready-for-agent'
    }

    It 'shows the Codex sign-in reminder: <Expected>, when <Name>' -Skip:(-not $script:BannerHasBash) -TestCases @(
        @{ Name = 'a Factory session finds codex signed out'; Stub = 'FACTORY_CLOUD=1; codex() { return 1; };'; Expected = $true }
        @{ Name = 'a Factory session finds codex signed in'; Stub = 'FACTORY_CLOUD=1; codex() { return 0; };'; Expected = $false }
        @{ Name = 'a Factory session has no codex'; Stub = 'FACTORY_CLOUD=1; PATH=;'; Expected = $false }
        @{ Name = 'another session finds codex signed out'; Stub = 'unset FACTORY_CLOUD; codex() { return 1; };'; Expected = $false }
    ) {
        param($Name, $Stub, $Expected)
        $command = $script:BannerGroups[0].hooks[1].command
        $out = (& $script:BannerBash -c "$Stub $command" | Out-String).Trim()
        $LASTEXITCODE | Should -Be 0
        if ($Expected)
        {
            ($out | ConvertFrom-Json).systemMessage | Should -Match ([regex]::Escape('codex login --device-auth'))
        }
        else
        {
            $out | Should -BeNullOrEmpty
        }
    }

    It 'lists the skill chain from ai-agents/AGENTS.d/authoring-agent-tooling.md, in order, using skills that exist' {
        $command = $script:BannerGroups[0].hooks[0].command
        # A slash after a word character is a path, such as docs/agents, not a skill.
        $bannerSkills = [regex]::Matches($command, '(?<![\w.])/([a-z][a-z-]+)') | ForEach-Object { $_.Groups[1].Value } |
            Where-Object { $_ -ne 'i-have-adhd' }
        foreach ($name in $bannerSkills + 'i-have-adhd')
        {
            (Test-Path (Join-Path $script:BannerRepo "ai-agents/skills/$name/SKILL.md")) -or
            (Test-Path (Join-Path $script:BannerRepo "claude/skills/$name/SKILL.md")) | Should -BeTrue -Because "/$name must be a real skill"
        }
        $agents = Get-Content (Join-Path $script:BannerRepo 'ai-agents/AGENTS.d/authoring-agent-tooling.md') -Raw
        $chain = [regex]::Match($agents, 'actual working chain \((.*?)\)\. Before proposing').Groups[1].Value
        $chain | Should -Not -BeNullOrEmpty
        $chainSkills = [regex]::Matches($chain, '(?:^|→ \[?)([a-z][a-z-]+)') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique
        $bannerSkills | Should -Be $chainSkills
    }
}

Describe 'root README skills table' {
    BeforeAll {
        $repo = Split-Path $PSScriptRoot -Parent
        $readme = Get-Content (Join-Path $repo 'README.md') -Raw
        $table = [regex]::Match($readme, '(?ms)^\| Skill \| Source \| Purpose \|\r?\n\|---\|---\|---\|\r?\n((?:\|.*\r?\n?)+)').Groups[1].Value
        $script:TableRows = @([regex]::Matches($table, '(?m)^\| `([^`]+)` \| ([^|]+?) \|') | ForEach-Object {
                [PSCustomObject]@{ Name = $_.Groups[1].Value; Source = $_.Groups[2].Value }
            })

        # Every skill folder the installers project: portable plus each runtime's native skills.
        $script:SkillDirs = @(foreach ($root in 'ai-agents/skills', 'claude/skills', 'codex/skills', 'pi/skills')
            {
                $rootPath = Join-Path $repo $root
                if (Test-Path -LiteralPath $rootPath)
                {
                    Get-ChildItem -LiteralPath $rootPath -Directory |
                        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md') } |
                        ForEach-Object { [PSCustomObject]@{ Name = $_.Name; Root = $root } }
                }
            })
    }

    It 'finds the table and the skill folders' {
        $script:TableRows.Count | Should -BeGreaterThan 0
        $script:SkillDirs.Count | Should -BeGreaterThan 0
    }

    It 'lists every skill folder exactly once, and no skill that has no folder' {
        $tableNames = @($script:TableRows.Name)
        $dirNames = @($script:SkillDirs.Name | Sort-Object -Unique)
        ($tableNames | Group-Object | Where-Object Count -GT 1).Name | Should -BeNullOrEmpty -Because 'each skill has one row'
        Compare-Object -ReferenceObject $dirNames -DifferenceObject ($tableNames | Sort-Object -Unique) |
            ForEach-Object { '{0} {1}' -f $_.SideIndicator, $_.InputObject } |
            Should -BeNullOrEmpty -Because '<= is a folder with no row, => is a row with no folder'
    }

    It 'marks every runtime-native skill as local' {
        $native = $script:SkillDirs | Where-Object Root -NE 'ai-agents/skills'
        foreach ($dir in $native)
        {
            ($script:TableRows | Where-Object Name -EQ $dir.Name).Source | Should -Be 'local' -Because "$($dir.Root)/$($dir.Name) is not a vendored copy"
        }
    }
}
