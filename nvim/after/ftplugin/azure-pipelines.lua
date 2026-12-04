-- Azure Pipelines buffers (filetype set in config/autocmds.lua). The filetype is not
-- `yaml`, so Neovim's yaml ftplugin never runs for it; mirror its buffer options here
-- so `gc` commenting and two-space indentation work. This file also makes the
-- filetype known to `:checkhealth vim.lsp`, which otherwise warns that
-- azure_pipelines_ls targets an unknown filetype.
vim.bo.comments = ':#'
vim.bo.commentstring = '# %s'
vim.bo.expandtab = true
vim.bo.shiftwidth = 2
vim.bo.softtabstop = 2
vim.opt_local.formatoptions:append('croql')
vim.opt_local.formatoptions:remove('t')

vim.b.undo_ftplugin = (vim.b.undo_ftplugin and vim.b.undo_ftplugin .. ' | ' or '')
  .. 'setlocal comments< commentstring< expandtab< shiftwidth< softtabstop< formatoptions<'
