if _G.user_config.profile == 'minimal' then
  return
end

local ss_ok, schemastore = pcall(require, 'schemastore')

-- Cleared augroup so re-sourcing this module replaces its autocmds (LspAttach
-- keymaps) instead of stacking duplicate handlers.
local augroup = vim.api.nvim_create_augroup('config.lsp', { clear = true })

-- powershell_es client ids whose workspace index has been primed (see LspAttach).
local pwsh_primed = {}

-- Shared LSP keymaps, attached per buffer on LspAttach
-- Note: K, [d, ]d, grn, grr, gri, gra are Neovim 0.11 built-in defaults — not remapped here.
vim.api.nvim_create_autocmd('LspAttach', {
  group = augroup,
  callback = function(ev)
    local map = function(keys, func, desc)
      vim.keymap.set('n', keys, func, { buffer = ev.buf, desc = desc })
    end
    map('gd', vim.lsp.buf.definition, 'Go to definition')
    map('gD', vim.lsp.buf.declaration, 'Go to declaration')
    map('<leader>rn', vim.lsp.buf.rename, 'Rename symbol')
    map('<leader>ca', vim.lsp.buf.code_action, 'Code action')
    map('<leader>d', vim.diagnostic.open_float, 'Show diagnostics')

    local client = vim.lsp.get_client_by_id(ev.data.client_id)

    -- Enable native LSP completion (autotrigger: complete as you type), but only
    -- for servers that advertise it (mirrors the documentHighlight guard below).
    -- The buffer-local 'autocomplete' goes off there, so the global one (options.lua)
    -- covers only non-LSP buffers and the two never open competing menus.
    if client and client:supports_method('textDocument/completion') then
      vim.lsp.completion.enable(true, ev.data.client_id, ev.buf, { autotrigger = true })
      vim.bo[ev.buf].autocomplete = false
    end

    -- Highlight other references to the symbol under the cursor on CursorHold
    -- (updatetime = 250); cleared on move. Skipped for servers without the capability.
    if client and client:supports_method('textDocument/documentHighlight') then
      local hl = vim.api.nvim_create_augroup('lsp_doc_highlight_' .. ev.buf, { clear = true })
      vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
        group = hl,
        buffer = ev.buf,
        callback = vim.lsp.buf.document_highlight,
      })
      vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI' }, {
        group = hl,
        buffer = ev.buf,
        callback = vim.lsp.buf.clear_references,
      })
    end

    -- Prime PowerShell workspace index once per client so cross-file gd works immediately.
    -- The fixed 3s delay stays: PSES reports no progress or readiness event for its
    -- workspace load, so there is nothing to wait on instead.
    if client and client.name == 'powershell_es' and not pwsh_primed[client.id] then
      pwsh_primed[client.id] = true
      vim.defer_fn(function()
        -- The client may have stopped during the 3s wait; requesting on a dead
        -- client errors, so bail if it's gone.
        if client:is_stopped() then
          return
        end
        client:request('workspace/symbol', { query = '' }, function() end)
      end, 3000)
    end
  end,
})

-- Give 'autocomplete' back to the buffer once no attached client offers completion.
vim.api.nvim_create_autocmd('LspDetach', {
  group = augroup,
  callback = function(ev)
    for _, c in ipairs(vim.lsp.get_clients({ bufnr = ev.buf })) do
      if c.id ~= ev.data.client_id and c:supports_method('textDocument/completion') then
        return
      end
    end
    vim.bo[ev.buf].autocomplete = vim.go.autocomplete
  end,
})

vim.diagnostic.config({
  signs = {
    text = {
      [vim.diagnostic.severity.ERROR] = '',
      [vim.diagnostic.severity.WARN] = '',
      [vim.diagnostic.severity.HINT] = '',
      [vim.diagnostic.severity.INFO] = '',
    },
  },
  virtual_text = { current_line = true },
  update_in_insert = false,
  underline = true,
  severity_sort = true,
  float = {
    border = 'rounded',
    source = true,
  },
})

-- JSON
vim.lsp.config('jsonls', {
  settings = {
    json = {
      schemas = ss_ok and schemastore.json.schemas() or {},
      validate = { enable = true },
    },
  },
})
vim.lsp.enable('jsonls')

-- YAML — plain `yaml` only. nvim-lspconfig's default also lists yaml.docker-compose,
-- yaml.gitlab and yaml.helm-values, which Neovim never sets (compose files detect as
-- `yaml`), so they only produced "Unknown filetype" warnings in :checkhealth.
vim.lsp.config('yamlls', {
  filetypes = { 'yaml' },
  settings = {
    yaml = {
      schemaStore = { enable = false, url = '' },
      schemas = ss_ok and schemastore.yaml.schemas({
        select = { 'docker-compose.yml' },
      }) or {},
      validate = true,
      completion = true,
      hover = true,
    },
  },
})
vim.lsp.enable('yamlls')

-- Azure Pipelines — attach only to the dedicated `azure-pipelines` filetype (set
-- in autocmds.lua), not to every `yaml` buffer as the server's default would. The
-- schema glob still covers the on-disk `*.y*l` names so validation/completion work.
vim.lsp.config('azure_pipelines_ls', {
  filetypes = { 'azure-pipelines' },
  settings = {
    yaml = {
      schemas = {
        ['https://raw.githubusercontent.com/microsoft/azure-pipelines-vscode/master/service-schema.json'] = { '*.y*l' },
      },
    },
  },
})
vim.lsp.enable('azure_pipelines_ls')

-- Bash, Markdown, Lua and Bicep are enabled without a PATH check: vim.lsp.enable checks
-- the cmd when a matching buffer opens and skips (logging to lsp.log) a server that is
-- not installed. A vim.fn.executable() miss here scans every PATH entry for every
-- PATHEXT, which cost ~40-120 ms per server at startup on Windows.

-- bash-language-server runs shellcheck when it is on PATH, so its findings show here
-- as well as in CI.
vim.lsp.enable('bashls')

vim.lsp.enable('marksman')

-- C# / .NET (Roslyn) — only when the dotnet SDK is available
if vim.fn.executable('dotnet') == 1 then
  require('roslyn').setup({}) -- registers + starts roslyn on the `cs` filetype
  vim.lsp.config('roslyn', {
    settings = {
      -- openFiles (not fullSolution) keeps background analysis cheap — perf-first
      ['csharp|background_analysis'] = { dotnet_analyzer_diagnostics_scope = 'openFiles' },
    },
  })
end

-- Lua — the repo's most-edited code is this Neovim config, so wire up
-- gd/hover/diagnostics for it.
vim.lsp.config('lua_ls', {
  settings = {
    Lua = {
      runtime = { version = 'LuaJIT' },
      -- `vim` is the editor global; without this every config buffer flags it as undefined
      diagnostics = { globals = { 'vim' } },
      workspace = { library = { vim.env.VIMRUNTIME } },
    },
  },
})
vim.lsp.enable('lua_ls')

-- Bicep. Neovim core detects the bicep and bicep-params filetypes.
vim.lsp.config('bicep', {
  cmd = { 'bicep-ls' },
  filetypes = { 'bicep', 'bicep-params' },
  -- bicep-ls 0.46.1 through 0.49.2: the `initialize` response omits hoverProvider,
  -- definitionProvider, and documentFormattingProvider, so Neovim's standard
  -- entry points (K, gd, format) refuse to dispatch even though the server
  -- answers those exact LSP methods correctly when queried directly
  -- (verified with raw client:request() calls). Patch the advertised
  -- capabilities after init so dispatch works; see dotfiles#157. Drop this
  -- once a bicep-ls release fixes the advertisement upstream.
  on_init = function(client)
    client.server_capabilities.hoverProvider = true
    client.server_capabilities.definitionProvider = true
    client.server_capabilities.documentFormattingProvider = true
  end,
})
vim.lsp.enable('bicep')

-- PowerShell (only if bundle path is set)
if _G.user_config.pwsh_bundle_path ~= '' then
  local _bundle = _G.user_config.pwsh_bundle_path
  local _temp = vim.fn.stdpath('cache')
  local _script = _bundle .. '/PowerShellEditorServices/Start-EditorServices.ps1'
  -- -File with one argv element per value (as dap.lua does), not a -Command string,
  -- so a quote or space in a path reaches the script unchanged.
  local _pses_args = {
    '-NoLogo',
    '-NoProfile',
    '-File',
    _script,
    '-BundledModulesPath',
    _bundle,
    '-LogPath',
    _temp .. '/powershell_es.log',
    '-SessionDetailsPath',
    _temp .. '/powershell_es.session.json',
    '-HostName',
    'nvim',
    '-HostProfileId',
    '0',
    '-HostVersion',
    '1.0.0',
    '-Stdio',
    '-LogLevel',
    'Information',
  }

  vim.lsp.config('powershell_es', {
    -- A function, so the pwsh path is looked up when the server starts, not at startup.
    -- vim.lsp would also reject a table cmd naming the MSIX pwsh stub; see user.lua.
    cmd = function(dispatchers)
      return vim.lsp.rpc.start({ _G.user_config.pwsh_exe(), unpack(_pses_args) }, dispatchers)
    end,
    filetypes = { 'ps1' },
    root_dir = function(bufnr, cb)
      local fname = vim.api.nvim_buf_get_name(bufnr)
      local dir = vim.fn.fnamemodify(fname, ':h')
      -- Project boundary. `.git`/`.jj` may be a FILE, not a dir (this repo's own
      -- bare-worktree layout), which vim.fs.root matches either way; `.jj` covers
      -- non-colocated Jujutsu repos that have no `.git`.
      local boundary = vim.fs.root(bufnr, { '.git', '.jj' })
      -- Nearest ancestor holding a PowerShell manifest, searched upward from the
      -- buffer. Bounded to the project so a stray *.psd1 in $HOME can't hijack the
      -- root (same escape rationale as the lint hook boundary in CLAUDE.md).
      -- boundary and manifest lie on the same ancestor chain, so a manifest inside
      -- the project is a path at least as long as the boundary; a shorter one sits
      -- above it and is rejected.
      local manifest = vim.fs.root(bufnr, function(name)
        return name:match('%.psd1$') ~= nil or name:match('%.psm1$') ~= nil
      end)
      if manifest and (not boundary or #manifest >= #boundary) then
        return cb(manifest)
      end
      cb(boundary or dir)
    end,
    -- Code formatting to match VS Code. The preset is set per client in before_init.
    settings = {
      powershell = {
        codeFormatting = {
          preset = 'Allman',
          pipelineIndentationStyle = 'IncreaseIndentationForFirstPipeline',
          useCorrectCasing = true,
          useConstantStrings = true,
          trimWhitespaceAroundPipe = true,
          whitespaceBetweenParameters = true,
          avoidSemicolonsAsLineTerminators = true,
          autoCorrectAliases = true,
        },
      },
    },
    -- Allman, or OTBS under a root in vim.g.pwsh_otbs_roots. Edit config.settings in
    -- place: the client keeps a reference to it from creation and sends it in
    -- workspace/didChangeConfiguration after initialize, so a new table would be ignored.
    before_init = function(_, config)
      config.settings.powershell.codeFormatting.preset = _G.user_config.pwsh_format_preset(config.root_dir)
    end,
  })
  vim.lsp.enable('powershell_es')
end
