Architecture lens (sonnet): 5 LOW, none blocking.
A1 README.md:115 provenance prose duplicates names, no check (dup D1); fix: origin frontmatter key or drop the name list. introduced.
A2 script:24 $sourceRoots hardcoded; also in tests/agent-skills.Tests.ps1:8-12 and installers; a 5th root silently dropped. introduced.
A3 script:90-93 no duplicate-name check. introduced.
A4 script location in .github/scripts (others there are CI-called); say so in header or move. introduced.
A5 Get-FrontmatterValue:35-60 $Key interpolated unescaped into regex; optional [regex]::Escape. introduced.
