local autocmd = vim.api.nvim_create_autocmd
-- Cleared augroup so re-sourcing this module replaces its autocmds instead of
-- stacking duplicates (double whitespace-strips, autosaves, etc.).
local augroup = vim.api.nvim_create_augroup('config.autocmds', { clear = true })

-- Highlight on yank
autocmd('TextYankPost', {
  group = augroup,
  callback = function()
    vim.hl.on_yank({ timeout = 200 })
  end,
})

-- Remove trailing whitespace on save. Markdown is deliberately excluded: two
-- trailing spaces are a hard line break in Markdown, so stripping them silently
-- rewrites the document — and combined with the FocusLost `wall` autosave it
-- would mangle Markdown on every alt-tab. winsaveview/winrestview + keeppatterns
-- preserve the cursor/view and the last-search pattern the plain :s would clobber.
autocmd('BufWritePre', {
  group = augroup,
  callback = function(ev)
    -- Skip non-modifiable buffers (the substitute raises E21) and diff/patch buffers,
    -- where trailing whitespace is content.
    if not vim.bo[ev.buf].modifiable or vim.bo[ev.buf].filetype == 'diff' then
      return
    end
    if vim.bo.filetype == 'markdown' then
      return
    end
    local view = vim.fn.winsaveview()
    vim.cmd([[keeppatterns %s/\s\+$//e]])
    vim.fn.winrestview(view)
  end,
})

-- Return to last edit position
autocmd('BufReadPost', {
  group = augroup,
  callback = function()
    local mark = vim.api.nvim_buf_get_mark(0, '"')
    local lcount = vim.api.nvim_buf_line_count(0)
    if mark[1] > 0 and mark[1] <= lcount then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

-- Azure Pipelines filetype detection. Covers both the `*.azure-pipelines.yml`
-- convention and the Azure DevOps default filename `azure-pipelines.yml` at repo
-- root, so azure_pipelines_ls (not yamlls) attaches to both. See lsp.lua.
-- Registered with vim.filetype so :checkhealth and vim.filetype.match know it.
vim.filetype.add({
  filename = {
    ['azure-pipelines.yml'] = 'azure-pipelines',
    ['azure-pipelines.yaml'] = 'azure-pipelines',
  },
  pattern = {
    ['.*%.azure%-pipelines%.ya?ml'] = 'azure-pipelines',
  },
})

-- The azure-pipelines filetype has no Treesitter grammar of its own; map it to
-- the yaml parser so highlighting/indent work (azure_pipelines_ls still attaches
-- exclusively via the dedicated filetype). See lsp.lua.
vim.treesitter.language.register('yaml', 'azure-pipelines')

-- Neovim core detects *.bicep as `bicep` and *.bicepparam as `bicep-params`.
-- bicep-params has no Treesitter grammar of its own; map it to the bicep parser.
-- Unlike azure-pipelines->yaml (a lossless superset), this is partial: the grammar
-- parses `using` clean but errors on `param x = value` assignments (the value node
-- lands in an ERROR/type subtree), so those lines mis-highlight. Partial beats none;
-- indent queries work.
vim.treesitter.language.register('bicep', 'bicep-params')

-- Reload buffer when file changes externally (autoread is on by default in Neovim;
-- checktime is needed to actually trigger it in terminal workflows)
autocmd({ 'FocusGained', 'BufEnter' }, {
  group = augroup,
  callback = function()
    if vim.fn.mode() ~= 'c' then
      vim.cmd('checktime')
    end
  end,
})

-- Save all modified buffers when Neovim loses focus
autocmd('FocusLost', {
  group = augroup,
  callback = function()
    vim.cmd('silent! wall')
  end,
})

-- Equalise window sizes when the terminal is resized
autocmd('VimResized', {
  group = augroup,
  callback = function()
    vim.cmd('wincmd =')
  end,
})

-- Show absolute line numbers in insert mode, relative in normal mode
autocmd('InsertEnter', {
  group = augroup,
  callback = function()
    if vim.wo.number then
      vim.wo.relativenumber = false
    end
  end,
})
autocmd('InsertLeave', {
  group = augroup,
  callback = function()
    if vim.wo.number then
      vim.wo.relativenumber = true
    end
  end,
})

-- Disable automatic comment leader continuation on Enter
autocmd('FileType', {
  group = augroup,
  pattern = '*',
  callback = function()
    vim.opt_local.formatoptions:remove({ 'r', 'o', 'c' })
  end,
})

-- Markdown-specific settings
autocmd('FileType', {
  group = augroup,
  pattern = 'markdown',
  callback = function()
    vim.opt_local.wrap = true
    vim.opt_local.spell = true
    vim.opt_local.linebreak = true
  end,
})

-- Alternate between a source file and its mirrored test file (C# / PowerShell).
--   C#:  src/<Proj>/<rest>/Foo.cs   <->  tests/<Proj>.Tests/<rest>/FooTests.cs
--   PS:  src/<rest>/Foo.ps1         <->  tests/<rest>/Foo.Tests.ps1
-- Opens the counterpart if it exists, otherwise an unsaved buffer at the target
-- path (parent dirs are created on first write, not on navigation).
local function alternate_test_file()
  local abs = vim.api.nvim_buf_get_name(0):gsub('\\', '/')
  if abs == '' then
    return vim.notify('Alternate: no file in buffer', vim.log.levels.WARN)
  end
  local root = vim.fs.root(abs, { '.git', '.jj' })
  if not root then
    return vim.notify('Alternate: not inside a project (no .git/.jj root)', vim.log.levels.WARN)
  end
  root = root:gsub('\\', '/')

  -- Segments relative to the project root, so only the project's own top-level
  -- src/ or tests/ anchors the toggle (not an ancestor or a nested one).
  local segs = vim.split(abs:sub(#root + 2), '/', { plain = true })
  if segs[1] ~= 'src' and segs[1] ~= 'tests' then
    return vim.notify('Alternate: not under the project src/ or tests/ tree', vim.log.levels.WARN)
  end

  local to_test = segs[1] == 'src'
  local is_cs = vim.bo.filetype == 'cs'
  segs[1] = to_test and 'tests' or 'src'

  -- C# only: the project folder (segment after src/tests) gains/loses the .Tests
  -- suffix; #segs > 2 means such a folder exists (segs[2] is not the file itself).
  if is_cs and #segs > 2 then
    segs[2] = to_test and (segs[2] .. '.Tests') or segs[2]:gsub('%.Tests$', '')
  end

  -- filename suffix
  local name = segs[#segs]
  if is_cs then
    name = to_test and name:gsub('%.cs$', 'Tests.cs') or name:gsub('Tests%.cs$', '.cs')
  else -- ps1
    name = to_test and name:gsub('%.ps1$', '.Tests.ps1') or name:gsub('%.Tests%.ps1$', '.ps1')
  end
  segs[#segs] = name

  local target = root .. '/' .. table.concat(segs, '/')
  vim.cmd.edit(vim.fn.fnameescape(target))
  if vim.fn.filereadable(target) == 0 then
    vim.api.nvim_create_autocmd('BufWritePre', {
      buffer = 0,
      once = true,
      callback = function(ev)
        vim.fn.mkdir(vim.fn.fnamemodify(ev.match, ':h'), 'p')
      end,
    })
  end
end

-- Lazy-bind the alternate-file keymap only in C#/PowerShell buffers
autocmd('FileType', {
  group = augroup,
  pattern = { 'cs', 'ps1' },
  callback = function(ev)
    vim.keymap.set('n', '<leader>A', alternate_test_file, { buffer = ev.buf, desc = 'Alternate source/test file' })
  end,
})
