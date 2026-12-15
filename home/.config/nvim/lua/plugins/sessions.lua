-- One session per working folder. A folder's session is restored when nvim is
-- started there with no file arguments, and saved on exit only for a nvim that
-- was started that way (or where <leader>S / <leader>L adopted the workspace),
-- so `nvim file` and git's commit editor never overwrite the saved workspace.
return {
  {
    'stevearc/resession.nvim',
    lazy = false,
    opts = {},
    config = function(_, opts)
      local resession = require('resession')
      resession.setup(opts)

      -- One file per folder: resession maps path separators to '_', so
      -- '/tmp/a_b/c' and '/tmp/a/b_c' would share a file, and encoding the
      -- path itself can exceed a filename limit. The key is the folder's name
      -- plus a hash of its full literal path. It is taken from the global
      -- cwd, and env expansion is off so a folder named '$USER' stays itself.
      local function key()
        local dir = vim.fs.normalize(vim.fn.getcwd(-1, -1), { expand_env = false })
        local name = vim.fs.basename(dir):gsub('[^%w%-%.]', '_'):sub(1, 40)
        return name .. '-' .. vim.fn.sha256(dir)
      end

      local function has_unsaved()
        for _, b in ipairs(vim.api.nvim_list_bufs()) do
          if vim.api.nvim_buf_is_loaded(b) and vim.bo[b].modified then return true end
        end
        return false
      end

      -- Restoring resets the editor and force-deletes buffers, so it must not
      -- run over unsaved edits.
      local function load(silent)
        if has_unsaved() then
          vim.notify('Session not restored: there are unsaved buffers', vim.log.levels.WARN)
          return false
        end
        resession.load(key(), { dir = 'dirsession', silence_errors = silent })
        return true
      end

      local adopted  -- session key this nvim owns; nil for a one-off editor
      local group = vim.api.nvim_create_augroup('FolderSessions', { clear = true })

      vim.api.nvim_create_autocmd('StdinReadPre', {
        group = group,
        callback = function() vim.g.sessions_stdin = true end,
      })
      -- nested: resession triggers FileType/BufRead on restored buffers, which
      -- an autocmd without `nested` would suppress.
      vim.api.nvim_create_autocmd('VimEnter', {
        group = group,
        nested = true,
        callback = function()
          -- Only an interactive workspace opts in; scripted --headless runs
          -- and a restore refused over unsaved buffers leave the saved layout alone.
          if #vim.api.nvim_list_uis() == 0 or vim.fn.argc(-1) ~= 0 or vim.g.sessions_stdin then return end
          -- `nvim -c 'edit file'` opens its file before VimEnter without
          -- adding an argument; only an untouched empty workspace is restored over.
          local bufs = vim.api.nvim_list_bufs()
          if #bufs > 1 or vim.api.nvim_buf_get_name(bufs[1]) ~= ''
            or vim.bo[bufs[1]].modified or vim.api.nvim_buf_line_count(bufs[1]) > 1
            or #vim.api.nvim_buf_get_lines(bufs[1], 0, 1, false)[1] > 0 then return end
          if load(true) then adopted = key() end
        end,
      })
      vim.api.nvim_create_autocmd('VimLeavePre', {
        group = group,
        callback = function()
          -- After a :cd the global cwd and buffers belong to another folder,
          -- so they must not be written under the folder this nvim adopted.
          if adopted and adopted == key() then
            resession.save(adopted, { dir = 'dirsession', notify = false })
          end
        end,
      })

      vim.keymap.set('n', '<leader>S', function()
        adopted = key()
        resession.save(adopted, { dir = 'dirsession' })
      end, { desc = 'Save Session' })
      vim.keymap.set('n', '<leader>L', function()
        if load(false) then adopted = key() end
      end, { desc = 'Load Session' })
    end,
  },
}
