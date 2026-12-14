-- One session per working folder, saved on exit and restored when nvim is
-- started with no file arguments.
return {
  {
    'stevearc/resession.nvim',
    lazy = false,
    opts = {},
    config = function(_, opts)
      local resession = require('resession')
      resession.setup(opts)
      local function name() return vim.fn.getcwd() end
      vim.api.nvim_create_autocmd('VimEnter', {
        callback = function()
          if vim.fn.argc(-1) == 0 then
            resession.load(name(), { dir = 'dirsession', silence_errors = true })
          end
        end,
      })
      vim.api.nvim_create_autocmd('VimLeavePre', {
        callback = function() resession.save(name(), { dir = 'dirsession', notify = false }) end,
      })
      vim.keymap.set('n', '<leader>S', function()
        resession.save(name(), { dir = 'dirsession' })
      end, { desc = 'Save Session' })
      vim.keymap.set('n', '<leader>L', function()
        resession.load(name(), { dir = 'dirsession' })
      end, { desc = 'Load Session' })
    end,
  },
}
