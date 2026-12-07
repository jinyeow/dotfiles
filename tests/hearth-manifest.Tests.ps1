#Requires -Version 7
# Pester tests for hearth.jsonc, the hearth Manifest of the Windows placements.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:RepoRoot = Split-Path $PSScriptRoot -Parent
    $script:Manifest = Get-Content -Raw (Join-Path $script:RepoRoot 'hearth.jsonc') | ConvertFrom-Json
    $script:Placements = foreach ($module in $script:Manifest.modules.PSObject.Properties)
    {
        foreach ($placement in $module.Value)
        {
            [pscustomobject]@{ Module = $module.Name; Source = $placement.source; Target = $placement.target.windows }
        }
    }
}

Describe 'hearth.jsonc' {
    It 'is a version 1 Manifest with placements' {
        $script:Manifest.version | Should -Be 1
        @($script:Placements).Count | Should -BeGreaterThan 0
    }

    It 'gives every placement a Windows target under a hearth token' {
        foreach ($placement in $script:Placements)
        {
            $placement.Target | Should -Match '^\{(home|config|localappdata|appdata|documents)\}/' -Because "$($placement.Module): $($placement.Source)"
        }
    }

    It 'has a source in the repo for every placement' {
        foreach ($placement in $script:Placements)
        {
            Test-Path (Join-Path $script:RepoRoot $placement.Source) | Should -BeTrue -Because "$($placement.Module): $($placement.Source)"
        }
    }

    It 'places each target file once' {
        # hearth expands a folder source to one target per file and rejects a Manifest where two
        # placements land on the same file.
        $targets = foreach ($placement in $script:Placements)
        {
            $sourcePath = Join-Path $script:RepoRoot $placement.Source
            if (Test-Path $sourcePath -PathType Container)
            {
                foreach ($file in Get-ChildItem -Path $sourcePath -File -Recurse -Force)
                {
                    "$($placement.Target)/$([IO.Path]::GetRelativePath($sourcePath, $file.FullName).Replace('\', '/'))"
                }
            }
            else
            {
                $placement.Target
            }
        }
        $duplicates = @($targets | Group-Object -NoElement | Where-Object Count -GT 1 | ForEach-Object Name)
        $duplicates | Should -BeNullOrEmpty
    }
}
