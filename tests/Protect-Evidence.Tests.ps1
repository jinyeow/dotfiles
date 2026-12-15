#Requires -Version 7
# Behavioural tests for ai-agents/skills/to-pullrequest/scripts/Protect-Evidence.ps1, the secret
# scan that to-pullrequest runs on Verification run evidence before it posts anything (#364).
# Every fake secret is built at run time, so the repo's own gitleaks scan never sees one.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:RepoRoot = Split-Path $PSScriptRoot -Parent
    $script:Script = Join-Path $script:RepoRoot 'ai-agents/skills/to-pullrequest/scripts/Protect-Evidence.ps1'
    $script:Work = Join-Path ([IO.Path]::GetTempPath()) ('protect-evidence-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $script:Work -Force | Out-Null
    $script:Token = 'ghp_' + ('aB3dE6gH9jK2mN5pQ8sT1vW4yZ7bC0eF3hJ6'.Substring(0, 36))

    # Runs the script on new files holding these texts, with PATH as given.
    function Invoke-Protect
    {
        param([string[]] $Text, [string] $PathEnv = $env:PATH)
        $files = [System.Collections.Generic.List[string]]::new()
        foreach ($t in $Text)
        {
            $file = Join-Path $script:Work ([guid]::NewGuid().ToString() + '.txt')
            Set-Content -LiteralPath $file -Value $t -NoNewline
            $files.Add($file)
        }
        $saved = $env:PATH
        try
        {
            $env:PATH = $PathEnv
            $output = & (Get-Process -Id $PID).Path -NoProfile -File $script:Script @files 2>&1
            $exit = $LASTEXITCODE
        }
        finally { $env:PATH = $saved }
        [pscustomobject]@{
            ExitCode = $exit
            Output = $output -join "`n"
            Files = @($files | ForEach-Object { if (Test-Path -LiteralPath $_) { Get-Content -LiteralPath $_ -Raw } else { $null } })
        }
    }

    $script:NoGitleaksPath = (@($env:PATH -split [IO.Path]::PathSeparator | Where-Object {
                $_ -and -not (Test-Path -LiteralPath (Join-Path $_ 'gitleaks')) -and -not (Test-Path -LiteralPath (Join-Path $_ 'gitleaks.exe'))
            }) -join [IO.Path]::PathSeparator)
}

AfterAll {
    Remove-Item -LiteralPath $script:Work -Recurse -Force -ErrorAction SilentlyContinue
}

Describe 'Protect-Evidence.ps1' {
    It 'redacts a fake token that a Verification run printed, and names the rule' {
        $result = Invoke-Protect "AC1 output`nyour token is $script:Token`ndone" $script:NoGitleaksPath
        $result.ExitCode | Should -Be 0
        $result.Files[0] | Should -Not -Match ([regex]::Escape($script:Token))
        $result.Files[0] | Should -Match '\[REDACTED:github-token\]'
        $result.Files[0] | Should -Match 'AC1 output'
        $result.Output | Should -Match 'redacted 1 \(github-token\)'
    }

    It 'redacts <Name>' -TestCases @(
        @{ Name = 'an Authorization header'; Text = 'sent the header "Authorization: token SECRETVALUE1234" upstream'; Kept = 'sent the header' }
        @{ Name = 'a bearer token'; Text = 'sent Bearer SECRETVALUE1234abcd to the API'; Kept = 'to the API' }
        @{ Name = 'a gh auth status token line'; Text = "github.com`n  - Token: SECRETVALUE1234"; Kept = 'github.com' }
        @{ Name = 'an env assignment'; Text = "GITHUB_TOKEN=SECRETVALUE1234`nHOME_DIR=ok"; Kept = 'HOME_DIR=ok' }
        @{ Name = 'a PowerShell env table row'; Text = "Name                Value`nMY_API_KEY          SECRETVALUE1234"; Kept = 'Name' }
        @{ Name = 'a private key block'; Text = "-----BEGIN OPENSSH PRIVATE KEY-----`nSECRETVALUE1234`n-----END OPENSSH PRIVATE KEY-----`nafter"; Kept = 'after' }
    ) {
        $result = Invoke-Protect $Text $script:NoGitleaksPath
        $result.ExitCode | Should -Be 0
        $result.Files[0] | Should -Not -Match 'SECRETVALUE1234'
        $result.Files[0] | Should -Match '\[REDACTED:'
        $result.Files[0] | Should -Match ([regex]::Escape($Kept))
    }

    It 'redacts the user name in a home path and keeps the rest of the path' {
        $result = Invoke-Protect "/home/alice/repo`nC:\Users\alice\repo> run" $script:NoGitleaksPath
        $result.Files[0] | Should -Not -Match 'alice'
        $result.Files[0] | Should -Match ([regex]::Escape('/home/[REDACTED:user]/repo'))
        $result.Files[0] | Should -Match ([regex]::Escape('C:\Users\[REDACTED:user]\repo'))
    }

    It 'leaves a clean transcript unchanged and says so' {
        $text = "Hello, Ada`nPASS: the greeting is trimmed"
        $result = Invoke-Protect $text $script:NoGitleaksPath
        $result.ExitCode | Should -Be 0
        $result.Files[0] | Should -BeExactly $text
        $result.Output | Should -Match ': clean'
    }

    It 'says when gitleaks is not on PATH' {
        (Invoke-Protect 'clean' $script:NoGitleaksPath).Output | Should -Match 'gitleaks: not on PATH'
    }

    It 'exits 2 for a file it cannot read, after scanning the others' {
        $file = Join-Path $script:Work ([guid]::NewGuid().ToString() + '.txt')
        Set-Content -LiteralPath $file -Value "token: $script:Token" -NoNewline
        $saved = $env:PATH
        try
        {
            $env:PATH = $script:NoGitleaksPath
            $output = & (Get-Process -Id $PID).Path -NoProfile -File $script:Script (Join-Path $script:Work 'missing.txt') $file 2>&1
            $exit = $LASTEXITCODE
        }
        finally { $env:PATH = $saved }
        $exit | Should -Be 2
        ($output -join "`n") | Should -Match 'missing\.txt: not scanned'
        Get-Content -LiteralPath $file -Raw | Should -Not -Match ([regex]::Escape($script:Token))
    }

    It 'runs gitleaks when it is on PATH' -Skip:(-not (Get-Command gitleaks -ErrorAction SilentlyContinue)) {
        $result = Invoke-Protect "key: $script:Token"
        $result.ExitCode | Should -Be 0
        $result.Output | Should -Match 'gitleaks: ran'
        $result.Output | Should -Match 'gitleaks-'
        $result.Files[0] | Should -Not -Match ([regex]::Escape($script:Token))
    }
}

Describe 'to-pullrequest runs the evidence scan' {
    It 'runs Protect-Evidence.ps1 in step 1, before the branch guard and before anything is posted' {
        $skill = Get-Content (Join-Path $script:RepoRoot 'ai-agents/skills/to-pullrequest/SKILL.md') -Raw
        $step1 = [regex]::Match($skill, '(?ms)^1\. \*\*Evidence guard\.\*\*.*?(?=^2\. )').Value
        $step1 | Should -Match 'scripts/Protect-Evidence\.ps1'
        $step1 | Should -Match 'STOPPED: the evidence secret scan failed'
    }

    It 'tells the PR body to carry only scanned evidence' {
        Get-Content (Join-Path $script:RepoRoot 'ai-agents/skills/to-pullrequest/BODY-TEMPLATE.md') -Raw |
            Should -Match 'Protect-Evidence\.ps1'
    }
}
