#Requires -Version 7
<#
.SYNOPSIS
    Step 5: report which command-line tools the Neovim config uses are on PATH.

.DESCRIPTION
    Installs nothing. Prints each tool with where it was found, or how to get it. A missing
    tool is not a failure, so this step always returns nothing.
#>
[CmdletBinding()]
param()

$tools = @(
    [pscustomobject]@{ Name = 'tree-sitter'; For = 'building Treesitter parsers'; Get = 'winget install tree-sitter.tree-sitter-cli' }
    [pscustomobject]@{ Name = 'zig'; For = 'the C compiler for parsers and the org grammar'; Get = 'winget install zig.zig' }
    [pscustomobject]@{ Name = 'rg'; For = 'fzf-lua live grep'; Get = 'winget install BurntSushi.ripgrep.GNU' }
    [pscustomobject]@{ Name = 'fzf'; For = 'fzf-lua'; Get = 'winget install junegunn.fzf' }
    [pscustomobject]@{ Name = 'shellcheck'; For = 'bashls diagnostics'; Get = 'winget install koalaman.shellcheck' }
)

Write-Host '==> Tools' -ForegroundColor Cyan
foreach ($tool in $tools)
{
    $command = Get-Command $tool.Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command)
    {
        Write-Host "    $($tool.Name): $($command.Source)"
    }
    else
    {
        Write-Host "    $($tool.Name): missing, used for $($tool.For); $($tool.Get)"
    }
}
