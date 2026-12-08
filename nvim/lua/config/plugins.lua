vim.g.mapleader = ' '
vim.g.maplocalleader = '\\'

if _G.user_config.profile == 'minimal' then
  return
end

local specs = {
  -- Pinned to main: the maintained rewrite for Neovim 0.12+ (master is locked to
  -- 0.11 and crashes under 0.12 - its query_predicates call vim.treesitter's old
  -- get_node_text/get_range API). No configs.setup{} anymore - see treesitter.lua.
  -- main compiles parsers via the tree-sitter CLI (winget: tree-sitter.tree-sitter-cli);
  -- treesitter.lua points its CC at nvim/zigcc.cmd so zig alone builds them (no LLVM/MSVC).
  { src = 'https://github.com/nvim-treesitter/nvim-treesitter', version = 'main' },
  { src = 'https://github.com/nvim-treesitter/nvim-treesitter-textobjects', version = 'main' },
  -- Sticky function/class headers; uses Neovim's own vim.treesitter, not nvim-treesitter's modules.
  'https://github.com/nvim-treesitter/nvim-treesitter-context',
  -- fzf-lua: Neovim-native fzf frontend. Needs only the fzf BINARY (winget:
  -- junegunn.fzf / system package manager), not the junegunn/fzf vim plugin -
  -- fzf-lua never calls fzf#run/fzf#wrap or :FZF. Uses the same fzf binary as
  -- the shell integration (rfv/frg in the PS profile). The 'fzf-vim' profile
  -- creates the same :Files/:Rg/:Buffers/:Commands/:Lines commands as fzf.vim
  -- did, so all keymaps are unchanged. Adds LSP pickers (definitions,
  -- references, diagnostics) that the old VimL fzf.vim could not provide.
  'https://github.com/ibhagwan/fzf-lua',
  'https://github.com/tpope/vim-fugitive',
  'https://github.com/kylechui/nvim-surround',
  'https://github.com/stevearc/oil.nvim',
  'https://github.com/refractalize/oil-git-status.nvim',
  'https://github.com/stevearc/aerial.nvim',
  'https://github.com/catppuccin/nvim',
  'https://github.com/neovim/nvim-lspconfig',
  'https://github.com/seblyng/roslyn.nvim',
  'https://github.com/b0o/schemastore.nvim',
  'https://github.com/lewis6991/gitsigns.nvim',
  -- forge-agnostic branch/PR diff UI — `:DiffviewOpen origin/main...HEAD`; works for Azure
  -- DevOps PRs where octo.nvim, GitHub-only, does not; config in config/diffview.lua.
  -- The -plus fork, NOT sindrets/diffview.nvim: upstream's last commit is 2024-06-13 with
  -- 130 open issues. The fork keeps the `diffview` module namespace and the :Diffview*
  -- commands, so config/diffview.lua and the <leader>g* maps are unchanged. Requires only
  -- Neovim >= 0.10 (README); plenary is its test-runner dep, not a runtime one.
  'https://github.com/dlyongemallo/diffview-plus.nvim',
  'https://github.com/MeanderingProgrammer/render-markdown.nvim',
  -- orgmode compiles its own pinned tree-sitter-org grammar into its own plugin
  -- dir on setup(), independent of nvim-treesitter. Do NOT add 'org' to
  -- treesitter.lua's ensure_installed — two parser/org.so on the runtimepath make
  -- orgmode disown the parser and stop managing its version.
  'https://github.com/nvim-orgmode/orgmode',
  -- DAP client only. The PowerShell adapter (config/dap.lua) drives PowerShell
  -- Editor Services in -DebugServiceOnly mode over a named pipe — no debugger
  -- plugin needed, PSES *is* the debug server (same one VS Code uses).
  'https://github.com/mfussenegger/nvim-dap',
  -- Bracket/quote auto-pairing; config/autopairs.lua wires check_ts to nvim-treesitter.
  'https://github.com/windwp/nvim-autopairs',
}

-- load=true: sources plugin/ and ftdetect/ files immediately so subsequent
-- config modules (treesitter, lsp, ui, gitsigns) can use the plugins.
-- confirm=false: installs silently on a fresh machine.
vim.pack.add(specs, { load = true, confirm = false })

-- Neovim's own optional undo-tree viewer (:Undotree), shipped with 0.12; not a vim.pack spec.
vim.cmd.packadd('nvim.undotree')

-- ado-pr.nvim (local checkout, no git remote yet): loaded via rtp prepend instead of a
-- vim.pack spec so the machine-absolute path never enters nvim-pack-lock.json; its
-- plugin/ file is sourced at startup like any rtp plugin, and the guard makes it inert
-- on machines without the checkout. Switch to vim.pack once it has a remote.
local ado_pr = 'E:/Personal Projects/ado-pr.nvim'
if vim.fn.isdirectory(ado_pr) == 1 then
  vim.opt.rtp:prepend(ado_pr)
end
