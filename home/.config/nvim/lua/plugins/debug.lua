local is_win = vim.fn.has('win32') == 1
local mason = vim.fn.stdpath('data') .. '/mason/packages/'

return {
  {
    'mfussenegger/nvim-dap',
    keys = {
      { '<F5>',  function() require('dap').continue() end,          desc = 'Debug: Continue' },
      { '<F9>',  function() require('dap').toggle_breakpoint() end, desc = 'Debug: Breakpoint' },
      { '<F10>', function() require('dap').step_over() end,         desc = 'Debug: Step Over' },
      { '<F11>', function() require('dap').step_into() end,         desc = 'Debug: Step Into' },
      { '<F12>', function() require('dap').step_out() end,          desc = 'Debug: Step Out' },
      { '<leader>B', function() require('dap').toggle_breakpoint() end, desc = 'Breakpoint' },
    },
    config = function()
      local dap = require('dap')

      -- Mason's bin/ entries are shell wrappers (.cmd shims on Windows), which
      -- libuv cannot spawn directly there, so each adapter is started through
      -- its interpreter with the entry point inside the Mason package.
      dap.adapters.python = {
        type = 'executable',
        command = mason .. 'debugpy/venv/' .. (is_win and 'Scripts/python.exe' or 'bin/python'),
        args = { '-m', 'debugpy.adapter' },
      }
      dap.configurations.python = {
        { type = 'python', request = 'launch', name = 'Launch file', program = '${file}' },
      }

      dap.adapters['pwa-node'] = {
        type = 'server',
        host = 'localhost',
        port = '${port}',
        executable = {
          command = 'node',
          args = { mason .. 'js-debug-adapter/js-debug/src/dapDebugServer.js', '${port}' },
        },
      }
      local js = {
        { type = 'pwa-node', request = 'launch', name = 'Launch file',
          program = '${file}', cwd = '${workspaceFolder}' },
      }
      dap.configurations.javascript = js
      dap.configurations.typescript = js

      -- The adapter shells out to bash, mkfifo and pkill and needs bash 4 or 5
      -- (macOS's /bin/bash is 3.2; home.nix puts a newer bash on PATH). It is
      -- not registered on native Windows, where it would need WSL.
      if not is_win then
        local ext = mason .. 'bash-debug-adapter/extension/'
        dap.adapters.bashdb = {
          type = 'executable',
          command = 'node',
          args = { ext .. 'out/bashDebug.js' },
          name = 'bashdb',
        }
        dap.configurations.sh = {
          { type = 'bashdb', request = 'launch', name = 'Launch file',
            program = '${file}', cwd = '${fileDirname}',
            pathBashdb = ext .. 'bashdb_dir/bashdb', pathBashdbLib = ext .. 'bashdb_dir',
            pathMkfifo = 'mkfifo', pathPkill = 'pkill', pathCat = 'cat',
            pathBash = vim.fn.exepath('bash'), env = {}, args = {}, argsString = '',
            showDebugOutput = false, terminalKind = 'integrated' },
        }
      end
    end,
  },
}
