#Requires -Version 7
# Pester tests for nvim/lua/config/keymaps.lua (visual maps must not apply in select mode,
# no custom visual p), the BufWritePre trailing-whitespace strip and azure-pipelines
# filetype detection in autocmds.lua, the completion options in options.lua, and the
# LspAttach 'autocomplete' opt-out in lsp.lua.
# Each case runs headless Neovim with --clean and the repo nvim/ directory on rtp.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:nvim = Get-Command nvim -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if (-not $script:nvim)
    {
        throw 'nvim is not on PATH. Install Neovim 0.12+ to run tests/nvim-keymaps-autocmds.Tests.ps1 (this suite never skips).'
    }
    $script:nvimConfig = Join-Path (Split-Path $PSScriptRoot -Parent) 'nvim'

    $script:envKeys = @('HOME', 'XDG_CONFIG_HOME', 'XDG_DATA_HOME', 'XDG_STATE_HOME', 'XDG_CACHE_HOME', 'NVIM_PROFILE')
    $script:envSaved = @{}
    foreach ($k in $script:envKeys) { $script:envSaved[$k] = [Environment]::GetEnvironmentVariable($k) }

    $script:fakeHome = Join-Path $TestDrive 'home'
    $xdg = Join-Path $TestDrive 'xdg'
    New-Item -ItemType Directory -Path $script:fakeHome, $xdg | Out-Null
    $env:HOME = $script:fakeHome
    $env:XDG_CONFIG_HOME = Join-Path $xdg 'config'
    $env:XDG_DATA_HOME = Join-Path $xdg 'data'
    $env:XDG_STATE_HOME = Join-Path $xdg 'state'
    $env:XDG_CACHE_HOME = Join-Path $xdg 'cache'
    Remove-Item Env:NVIM_PROFILE -ErrorAction SilentlyContinue

    $script:caseIndex = 0

    # Runs a Lua body (which must return a table) in headless Neovim after loading the
    # named config module. Returns the table as a PSCustomObject.
    function script:Invoke-NvimCase
    {
        param(
            [Parameter(Mandatory)][ValidateSet('keymaps', 'autocmds', 'options', 'lsp')][string]$Module,
            [Parameter(Mandatory)][string]$Body
        )
        $script:caseIndex++
        $scriptPath = Join-Path $TestDrive "case$($script:caseIndex).lua"
        $outPath = Join-Path $TestDrive "case$($script:caseIndex).json"
        $errPath = Join-Path $TestDrive "case$($script:caseIndex).err"
        $workDir = ($TestDrive -replace '\\', '/')
        # lsp.lua returns early under the minimal profile.
        $luaProfile = if ($Module -eq 'lsp') { 'full' } else { 'minimal' }
        $lua = @"
vim.opt.rtp:prepend([==[$script:nvimConfig]==])
_G.user_config = { profile = '$luaProfile', pwsh_bundle_path = '' }
-- lsp.lua requires roslyn when dotnet is on PATH; the plugin is not on this rtp.
package.preload['roslyn'] = function() return { setup = function() end } end
vim.g.mapleader = ' '
require('config.$Module')
local workdir = [==[$workDir]==]
local result = (function()
$Body
end)()
local f = assert(io.open([==[$outPath]==], 'w'))
f:write(vim.json.encode(result))
f:close()
"@
        Set-Content -LiteralPath $scriptPath -Value $lua -Encoding utf8NoBOM
        & $script:nvim.Source --clean --headless -l $scriptPath 2> $errPath
        $stderr = Get-Content -LiteralPath $errPath -Raw
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $outPath))
        {
            throw "nvim exited $LASTEXITCODE for case script '$scriptPath'. stderr: $stderr"
        }
        return Get-Content -LiteralPath $outPath -Raw -Encoding utf8 | ConvertFrom-Json
    }
}

AfterAll {
    foreach ($k in $script:envKeys) { if ($null -eq $script:envSaved[$k]) { Remove-Item -LiteralPath "Env:$k" -ErrorAction Ignore } else { Set-Item -LiteralPath "Env:$k" -Value $script:envSaved[$k] } }
}

Describe 'keymaps visual-intent maps' {
    It 'defines <lhs> for visual mode and not select mode' -ForEach @(
        @{ lhs = 'J' }, @{ lhs = 'K' }, @{ lhs = '<' }, @{ lhs = '>' }, @{ lhs = '/' }, @{ lhs = '<Space>' }
    ) {
        $r = Invoke-NvimCase -Module keymaps -Body @"
return {
  x = vim.fn.maparg([==[$lhs]==], 'x'),
  s = vim.fn.maparg([==[$lhs]==], 's'),
}
"@
        $r.x | Should -Not -BeNullOrEmpty
        $r.s | Should -BeNullOrEmpty
    }

    It 'defines <lhs> in visual mode and not select mode' -ForEach @(
        @{ lhs = '<leader>y' }, @{ lhs = '<leader>p' }
    ) {
        $r = Invoke-NvimCase -Module keymaps -Body @"
return {
  x = vim.fn.maparg([==[$lhs]==], 'x'),
  s = vim.fn.maparg([==[$lhs]==], 's'),
}
"@
        $r.x | Should -Not -BeNullOrEmpty
        $r.s | Should -BeNullOrEmpty
    }

    It 'leaves visual p to the built-in' {
        $r = Invoke-NvimCase -Module keymaps -Body @'
return { p = vim.fn.maparg('p', 'x') }
'@
        $r.p | Should -BeNullOrEmpty
    }
}

Describe 'BufWritePre trailing-whitespace strip' {
    It 'strips trailing whitespace in a normal file' {
        $r = Invoke-NvimCase -Module autocmds -Body @'
local path = workdir .. '/normal.txt'
vim.cmd.edit(path)
vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'a  ', 'b\t' })
vim.cmd.write()
return { lines = vim.api.nvim_buf_get_lines(0, 0, -1, false) }
'@
        $r.lines | Should -Be @('a', 'b')
    }

    It 'skips a non-modifiable buffer without raising E21' {
        $r = Invoke-NvimCase -Module autocmds -Body @'
local path = workdir .. '/nomod.txt'
vim.cmd.edit(path)
vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'a  ' })
vim.bo.modifiable = false
local ok, err = pcall(vim.cmd.write)
return { ok = ok, err = tostring(err), lines = vim.api.nvim_buf_get_lines(0, 0, -1, false) }
'@
        $r.ok | Should -BeTrue -Because $r.err
        $r.lines | Should -Be @('a  ')
    }

    It 'skips a diff filetype' {
        $r = Invoke-NvimCase -Module autocmds -Body @'
local path = workdir .. '/change.diff'
vim.cmd.edit(path)
vim.bo.filetype = 'diff'
vim.api.nvim_buf_set_lines(0, 0, -1, false, { ' context  ' })
vim.cmd.write()
return { lines = vim.api.nvim_buf_get_lines(0, 0, -1, false) }
'@
        $r.lines | Should -Be @(' context  ')
    }
}

Describe 'azure-pipelines filetype detection' {
    It 'detects <name> as azure-pipelines through vim.filetype' -ForEach @(
        @{ name = 'azure-pipelines.yml' }, @{ name = 'azure-pipelines.yaml' },
        @{ name = 'build.azure-pipelines.yml' }, @{ name = 'build.azure-pipelines.yaml' }
    ) {
        $r = Invoke-NvimCase -Module autocmds -Body @"
return { ft = vim.filetype.match({ filename = workdir .. '/$name' }) or '' }
"@
        $r.ft | Should -BeExactly 'azure-pipelines'
    }

    It 'leaves other YAML files as yaml' {
        $r = Invoke-NvimCase -Module autocmds -Body @'
return { ft = vim.filetype.match({ filename = workdir .. '/pipelines.yml' }) or '' }
'@
        $r.ft | Should -BeExactly 'yaml'
    }
}

Describe 'completion options' {
    It 'enables fuzzy matching, the info popup and autocomplete' {
        $r = Invoke-NvimCase -Module options -Body @'
return { cot = vim.opt.completeopt:get(), ac = vim.o.autocomplete }
'@
        $r.cot | Should -Contain 'fuzzy'
        $r.cot | Should -Contain 'popup'
        $r.cot | Should -Contain 'noselect'
        $r.ac | Should -BeTrue
    }
}

Describe 'LspAttach autocomplete opt-out' {
    It 'turns autocomplete off in a buffer where LSP completion is enabled' {
        $r = Invoke-NvimCase -Module lsp -Body @'
vim.o.autocomplete = true
local client = {
  id = 3,
  name = 'fake',
  supports_method = function(_, m) return m == 'textDocument/completion' end,
}
vim.lsp.get_client_by_id = function() return client end
local enabled
vim.lsp.completion.enable = function(on) enabled = on end
local buf = vim.api.nvim_get_current_buf()
local other = vim.api.nvim_create_buf(true, false)
vim.api.nvim_exec_autocmds('LspAttach', { buffer = buf, data = { client_id = 3 } })
-- 'autocomplete' is buffer-local: a new buffer takes the global value.
local function effective(b)
  return vim.api.nvim_buf_call(b, function() return vim.o.autocomplete end)
end
return { enabled = enabled, attached = effective(buf), other = effective(other) }
'@
        $r.enabled | Should -BeTrue
        $r.attached | Should -BeFalse
        $r.other | Should -BeTrue
    }

    It 'turns autocomplete back on when the last completion client detaches' {
        $r = Invoke-NvimCase -Module lsp -Body @'
vim.o.autocomplete = true
local client = {
  id = 3,
  name = 'fake',
  supports_method = function(_, m) return m == 'textDocument/completion' end,
}
vim.lsp.get_client_by_id = function() return client end
vim.lsp.completion.enable = function() end
local buf = vim.api.nvim_get_current_buf()
vim.api.nvim_exec_autocmds('LspAttach', { buffer = buf, data = { client_id = 3 } })
local attached = vim.bo[buf].autocomplete
vim.lsp.get_clients = function() return { client } end
vim.api.nvim_exec_autocmds('LspDetach', { buffer = buf, data = { client_id = 3 } })
return { attached = attached, detached = vim.bo[buf].autocomplete }
'@
        $r.attached | Should -BeFalse
        $r.detached | Should -BeTrue
    }

    It 'keeps autocomplete off while another completion client stays attached' {
        $r = Invoke-NvimCase -Module lsp -Body @'
vim.o.autocomplete = true
local function fake(id)
  return { id = id, name = 'fake' .. id, supports_method = function(_, m) return m == 'textDocument/completion' end }
end
local clients = { [3] = fake(3), [4] = fake(4) }
vim.lsp.get_client_by_id = function(id) return clients[id] end
vim.lsp.completion.enable = function() end
local buf = vim.api.nvim_get_current_buf()
vim.api.nvim_exec_autocmds('LspAttach', { buffer = buf, data = { client_id = 3 } })
vim.api.nvim_exec_autocmds('LspAttach', { buffer = buf, data = { client_id = 4 } })
vim.lsp.get_clients = function() return { clients[3], clients[4] } end
vim.api.nvim_exec_autocmds('LspDetach', { buffer = buf, data = { client_id = 3 } })
return { detached = vim.bo[buf].autocomplete }
'@
        $r.detached | Should -BeFalse
    }
}
