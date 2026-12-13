#Requires -Version 7
# Pester test: winget/packages.json is the single package list. packages.ps1 reads it and installs
# each package from the source the file names, so a dry run must name exactly the packages in the
# file, no more and no fewer.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:Repo = Split-Path $PSScriptRoot -Parent
    $script:ScriptPath = Join-Path $script:Repo 'winget/packages.ps1'
    $script:JsonPath = Join-Path $script:Repo 'winget/packages.json'
}

Describe 'winget/packages.ps1' {
    It 'installs every package in packages.json from the source the file names, and nothing else' {
        $json = Get-Content -Raw $script:JsonPath | ConvertFrom-Json
        [string[]]$expected = foreach ($source in $json.Sources)
        {
            foreach ($package in $source.Packages)
            {
                "$($package.PackageIdentifier) $($source.SourceDetails.Name)"
            }
        }
        $expected | Should -Not -BeNullOrEmpty

        $output = & pwsh -NoProfile -File $script:ScriptPath -DryRun 6>&1 | Out-String
        $LASTEXITCODE | Should -Be 0
        [string[]]$planned = [regex]::Matches($output, '(?m)^\[DRY RUN\] winget install --id (\S+) --source (\S+)') |
            ForEach-Object { "$($_.Groups[1].Value) $($_.Groups[2].Value)" }

        Compare-Object -ReferenceObject ($expected | Sort-Object) -DifferenceObject ($planned | Sort-Object) | Should -BeNullOrEmpty
        $planned.Count | Should -Be $expected.Count -Because 'each package is installed once'
    }

    It 'reports failed installs after trying all packages and accepts an up-to-date package' {
        $fixture = Join-Path $TestDrive 'packages.ps1'
        Copy-Item -LiteralPath $script:ScriptPath -Destination $fixture
        @{
            Sources = @(
                @{
                    SourceDetails = @{ Name = 'test-source' }
                    Packages = @(
                        @{ PackageIdentifier = 'Test.Broken' }
                        @{ PackageIdentifier = 'Test.Current' }
                        @{ PackageIdentifier = 'Test.Unavailable' }
                        @{ PackageIdentifier = 'Test.Success' }
                    )
                }
            )
        } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $TestDrive 'packages.json')

        $attempted = [System.Collections.Generic.List[string]]::new()
        $codes = @{
            'Test.Broken' = 1
            'Test.Current' = 0x8A15002B
            'Test.Unavailable' = 2
            'Test.Success' = 0
        }
        function winget
        {
            $id = $args[2]
            $attempted.Add($id)
            Set-Variable -Name LASTEXITCODE -Scope 1 -Value $codes[$id]
        }

        { & $fixture } | Should -Throw '*Test.Broken (test-source, exit 1); Test.Unavailable (test-source, exit 2)*'
        ($attempted -join ', ') | Should -Be 'Test.Broken, Test.Current, Test.Unavailable, Test.Success'
    }
}
