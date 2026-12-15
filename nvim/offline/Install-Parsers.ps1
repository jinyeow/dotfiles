#Requires -Version 7
<#
.SYNOPSIS
    Step 2: build the Treesitter parsers listed in lua/config/treesitter.lua from codeload
    sources.

.DESCRIPTION
    nvim-treesitter (main) downloads each grammar from github.com and builds it with
    `tree-sitter build`. This step reads each parser's url and pinned revision from
    nvim-treesitter's own parsers.lua, stages the source from codeload, and points the
    parser's `install_info.path` at it, so nvim-treesitter builds from a local folder and
    skips the download. nvim-treesitter records each built revision under
    <data>/site/parser-info, so a re-run builds only missing or outdated parsers.
    Needs the tree-sitter CLI and a C compiler on PATH. Run after the plugins step.
    Writes progress to the host and returns one string per failure.
#>
[CmdletBinding()]
param(
    [string]$OptDir,
    [string]$TreesitterConfig = (Join-Path $PSScriptRoot '../lua/config/treesitter.lua'),
    [string]$ArchiveRoot = 'https://codeload.github.com'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')

function Get-ParserState
{
    # Asks nvim-treesitter for each parser's source and whether the built parser matches it.
    param([Parameter(Mandatory)][string[]]$Langs, [Parameter(Mandatory)][string]$WorkDir)
    $langsFile = Join-Path $WorkDir 'langs.json'
    $outFile = Join-Path $WorkDir 'state.json'
    Remove-Item $outFile -ErrorAction SilentlyContinue
    Set-Content -Path $langsFile -Value (ConvertTo-Json -InputObject $Langs -Compress) -Encoding utf8
    $init = Join-Path $WorkDir 'state.lua'
    Set-Content -Path $init -Encoding utf8 -Value @'
vim.cmd('packadd nvim-treesitter')
local config = require('nvim-treesitter.config')
local parsers = require('nvim-treesitter.parsers')
local langs = vim.json.decode(table.concat(vim.fn.readfile(vim.env.NVIMOFF_LANGS), '\n'))
local out = {}
for _, lang in ipairs(langs) do
  local info = parsers[lang] and parsers[lang].install_info
  if info then
    local so = vim.fs.joinpath(config.get_install_dir('parser'), lang .. '.so')
    local revfile = vim.fs.joinpath(config.get_install_dir('parser-info'), lang .. '.revision')
    local built = vim.uv.fs_stat(revfile) and vim.trim(table.concat(vim.fn.readfile(revfile), '\n'))
    out[lang] = {
      url = info.url,
      revision = info.revision,
      current = vim.uv.fs_stat(so) ~= nil and built == info.revision,
    }
  end
end
vim.fn.writefile({ vim.json.encode(out) }, vim.env.NVIMOFF_OUT)
'@
    $env:NVIMOFF_LANGS = $langsFile
    $env:NVIMOFF_OUT = $outFile
    $output = nvim --headless -u $init -c 'qa!' 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $outFile))
    {
        throw "nvim could not read nvim-treesitter's parser list (exit $LASTEXITCODE): $output"
    }
    return Get-Content $outFile -Raw | ConvertFrom-Json -AsHashtable
}

if (-not $OptDir) { $OptDir = Get-NvimOptDir }
if (-not (Test-Path (Join-Path $OptDir 'nvim-treesitter/lua/nvim-treesitter/parsers.lua')))
{
    return "parsers: nvim-treesitter is not under $OptDir; run the plugins step first."
}
if (-not (Get-Command tree-sitter -ErrorAction SilentlyContinue))
{
    return "parsers: the tree-sitter CLI is not on PATH (winget install tree-sitter.tree-sitter-cli)."
}
$compiler = Find-CCompiler
if (-not $compiler)
{
    return "parsers: no C compiler on PATH (winget install zig.zig)."
}
# Same shim the config sets in treesitter.lua: tree-sitter's build otherwise looks for MSVC.
if ($IsWindows -and -not $env:CC -and $compiler.Name -like 'zig*')
{
    $env:CC = (Resolve-Path (Join-Path $PSScriptRoot '../zigcc.cmd')).Path
}

$langs = Get-ParserList -Path $TreesitterConfig
$work = Join-Path ([IO.Path]::GetTempPath()) ('nvimts_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $work | Out-Null
$failures = [Collections.Generic.List[string]]::new()
try
{
    $state = Get-ParserState -Langs $langs -WorkDir $work
    foreach ($lang in $langs)
    {
        if (-not $state.ContainsKey($lang)) { $failures.Add("${lang}: nvim-treesitter has no such parser") }
    }
    $needed = @($langs | Where-Object { $state.ContainsKey($_) -and -not $state[$_].current })
    if ($needed.Count -eq 0)
    {
        Write-Host "==> Parsers: all $($state.Count) current" -ForegroundColor Cyan
        return $failures
    }

    Write-Host "==> Parsers: building $($needed.Count) (compiler: $($compiler.Name))" -ForegroundColor Cyan
    # markdown and markdown_inline share one repository, so stage each source once.
    $sources = @{}
    $stage = @{}
    foreach ($lang in $needed)
    {
        $key = "$($state[$lang].url)@$($state[$lang].revision)"
        try
        {
            if (-not $sources.ContainsKey($key))
            {
                $or = Get-OwnerRepo -Src $state[$lang].url
                $dest = Join-Path $work "src$($sources.Count)"
                Write-Host "    + $($or.Owner)/$($or.Repo)@$(Get-ShortRev $state[$lang].revision)"
                Install-CodeloadArchive -Owner $or.Owner -Repo $or.Repo -Rev $state[$lang].revision -Dest $dest -ArchiveRoot $ArchiveRoot
                $sources[$key] = $dest
            }
            $stage[$lang] = $sources[$key]
        }
        catch
        {
            $failures.Add("${lang}: fetch failed: $($_.Exception.Message)")
        }
    }
    if ($stage.Count -eq 0) { return $failures }

    $stageFile = Join-Path $work 'stage.json'
    Set-Content -Path $stageFile -Value ($stage | ConvertTo-Json -Compress) -Encoding utf8
    $init = Join-Path $work 'install.lua'
    # install() reloads parsers.lua and then fires User TSUpdate, so the paths are set there.
    # The job cap matches treesitter.lua: 512 MB per build against half the free memory.
    Set-Content -Path $init -Encoding utf8 -Value @'
vim.cmd('packadd nvim-treesitter')
local stage = vim.json.decode(table.concat(vim.fn.readfile(vim.env.NVIMOFF_STAGE), '\n'))
vim.api.nvim_create_autocmd('User', {
  pattern = 'TSUpdate',
  callback = function()
    local parsers = require('nvim-treesitter.parsers')
    for lang, root in pairs(stage) do
      parsers[lang].install_info.path = root
    end
  end,
})
local by_mem = math.floor(vim.uv.get_free_memory() / 2 / (512 * 1024 * 1024))
local jobs = math.max(1, math.min(vim.uv.available_parallelism(), by_mem))
local task = require('nvim-treesitter').install(vim.tbl_keys(stage), { force = true, max_jobs = jobs })
local ok, result = task:pwait(30 * 60 * 1000)
if not ok or not result then
  io.stderr:write('nvim-treesitter install failed: ' .. tostring(result) .. '\n')
  vim.cmd('cquit 1')
end
'@
    $env:NVIMOFF_STAGE = $stageFile
    $output = nvim --headless -u $init -c 'qa!' 2>&1 | Out-String
    $exit = $LASTEXITCODE
    Write-Verbose $output

    # Trust what nvim-treesitter recorded over the exit code.
    $after = Get-ParserState -Langs @($stage.Keys) -WorkDir $work
    $built = @($stage.Keys | Where-Object { $after[$_].current })
    foreach ($lang in ($stage.Keys | Where-Object { $_ -notin $built } | Sort-Object))
    {
        $failures.Add("${lang}: not built (nvim exit $exit). Re-run with -Verbose for nvim's output.")
    }
    Write-Host "    parsers: $($built.Count) of $($needed.Count) built"
}
finally
{
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item Env:NVIMOFF_LANGS, Env:NVIMOFF_OUT, Env:NVIMOFF_STAGE -ErrorAction SilentlyContinue
}
return $failures
