#Requires -Version 7
# Pester tests for nvim/lua/config/lsp.lua. Each case starts headless Neovim with --clean
# (no user config, no plugins), stubs what the case needs inside Neovim, loads only the
# lsp module from this repo with a full-profile user_config, and asserts the result.
# No language server is started.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSafety.ps1')
    $script:nvim = Get-Command nvim -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if (-not $script:nvim)
    {
        throw 'nvim is not on PATH. Install Neovim 0.12+ to run tests/nvim-lsp.Tests.ps1 (this suite never skips).'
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

    # Runs one Lua case in a fresh headless Neovim. The prelude sets bundle_path (the
    # pwsh_bundle_path) and may install stubs; it runs before config.lsp loads. Every
    # vim.fn.executable call is recorded in executable_calls, and dotnet reports 0 so
    # the roslyn plugin is never required. The body must return a table.
    function script:Invoke-LspCase
    {
        param(
            [string]$Prelude = '',
            [Parameter(Mandatory)][string]$Body
        )
        $script:caseIndex++
        $scriptPath = Join-Path $TestDrive "case$($script:caseIndex).lua"
        $outPath = Join-Path $TestDrive "case$($script:caseIndex).json"
        $errPath = Join-Path $TestDrive "case$($script:caseIndex).err"
        $lua = @"
vim.opt.rtp:prepend([==[$script:nvimConfig]==])
bundle_path = ''
$Prelude
executable_calls = {}
local real_executable = vim.fn.executable
vim.fn.executable = function(name)
  executable_calls[#executable_calls + 1] = name
  if name == 'dotnet' then
    return 0
  end
  return real_executable(name)
end
_G.user_config = { profile = 'full', pwsh_bundle_path = bundle_path, pwsh_exe = function() return 'pwsh' end }
require('config.lsp')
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

Describe 'server enablement' {
    It 'enables <name> without probing PATH at startup' -ForEach @(
        @{ name = 'marksman' }, @{ name = 'lua_ls' }, @{ name = 'bicep' }, @{ name = 'bashls' }
    ) {
        $r = Invoke-LspCase -Body @"
return { enabled = vim.lsp.is_enabled('$name'), calls = executable_calls }
"@
        $r.enabled | Should -BeTrue
        $r.calls | Should -Not -Contain 'marksman'
        $r.calls | Should -Not -Contain 'lua-language-server'
        $r.calls | Should -Not -Contain 'bicep-ls'
        $r.calls | Should -Not -Contain 'bash-language-server'
    }
}

Describe 'powershell_es command' {
    It 'passes the bundle paths as separate -File arguments, so a quote in a path survives' {
        $r = Invoke-LspCase -Prelude @'
bundle_path = [[C:/Users/o'brien/PSES]]
'@ -Body @'
local argv
vim.lsp.rpc.start = function(cmd) argv = cmd return {} end
vim.lsp.config.powershell_es.cmd({})
return { argv = argv }
'@
        $argv = @($r.argv)
        $argv[0] | Should -BeExactly 'pwsh'
        $argv | Should -Not -Contain '-Command'
        $fileAt = [array]::IndexOf($argv, '-File')
        $fileAt | Should -BeGreaterThan 0
        $argv[$fileAt + 1] | Should -BeExactly "C:/Users/o'brien/PSES/PowerShellEditorServices/Start-EditorServices.ps1"
        $argv[[array]::IndexOf($argv, '-BundledModulesPath') + 1] | Should -BeExactly "C:/Users/o'brien/PSES"
        $argv | Should -Contain '-Stdio'
    }
}

Describe 'powershell_es workspace priming' {
    It 'requests workspace/symbol once per client without writing to the client object' {
        $r = Invoke-LspCase -Body @'
local requests = 0
local client = {
  id = 7,
  name = 'powershell_es',
  supports_method = function() return false end,
  is_stopped = function() return false end,
  request = function(_, method) if method == 'workspace/symbol' then requests = requests + 1 end end,
}
vim.lsp.get_client_by_id = function() return client end
vim.defer_fn = function(fn) fn() end
local buf = vim.api.nvim_get_current_buf()
for _ = 1, 2 do
  vim.api.nvim_exec_autocmds('LspAttach', { buffer = buf, data = { client_id = 7 } })
end
local fields = {}
for k in pairs(client) do fields[#fields + 1] = k end
table.sort(fields)
return { requests = requests, fields = fields }
'@
        $r.requests | Should -Be 1
        $r.fields | Should -Be @('id', 'is_stopped', 'name', 'request', 'supports_method')
    }
}
