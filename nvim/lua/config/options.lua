local opt = vim.opt

opt.number = true
opt.relativenumber = true

opt.tabstop = 4
opt.shiftwidth = 4
opt.shiftround = true -- round indent to nearest multiple of shiftwidth
opt.expandtab = true
opt.smartindent = true

opt.wrap = false
opt.breakindent = true -- visually indent wrapped lines to match the start of the line

opt.ignorecase = true
opt.smartcase = true

opt.termguicolors = true
opt.signcolumn = 'yes'
opt.cursorline = true
opt.scrolloff = 8
opt.sidescrolloff = 8

opt.mouse = 'a'
opt.undofile = true
opt.swapfile = false
opt.backup = false
opt.updatetime = 250
-- Neovim's default. No which-key popup here, so a short timeout buys nothing,
-- and no leader mapping is a prefix of a longer one, so nothing is delayed by it.
opt.timeoutlen = 1000
opt.ttimeoutlen = 10

opt.splitright = true
opt.splitbelow = true

-- 0.12 native completion: fuzzy matching, an info popup for the selected item, and
-- 'autocomplete' (menu as you type from the 'complete' sources). lsp.lua turns
-- 'autocomplete' off per buffer where LSP completion autotriggers instead.
opt.completeopt = 'menu,menuone,noselect,fuzzy,popup'
opt.autocomplete = true

opt.synmaxcol = 240
opt.nrformats = 'hex' -- <C-a>/<C-x> increments decimal and hex only, not octal
opt.showmatch = true -- briefly flash matching bracket/paren on insertion
opt.wildmode = 'list:longest,full' -- Tab: fill to longest common prefix + list, then cycle

opt.list = true
opt.listchars = { tab = '» ', trail = '·', nbsp = '·', extends = '›', precedes = '‹' }

-- Fallback file exclusions for native :find / command-mode tab completion.
-- FZF ignores this (uses fd/rg), so this only matters on machines without FZF.
opt.wildignore = {
  '*.o',
  '*.obj',
  '*.pyc',
  '*.pyo',
  '*.class',
  '*.dll',
  '*.pdb',
  '*/.git/*',
  '*/.hg/*',
  '*/.svn/*',
  '*/node_modules/*',
  '*/dist/*',
  '*/build/*',
  '*/_build/*',
  'tags',
  '*.min.js',
  '*.min.css',
}

-- Clipboard: not set to unnamedplus — win32yank process overhead causes
-- perceptible delay on every d/c/x/y. Use "+y / "+p explicitly instead
-- (keymaps in keymaps.lua).

-- Netrw
vim.g.netrw_banner = 0
vim.g.netrw_winsize = 25
