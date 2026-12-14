local function mason_bin(name)
  return vim.fn.stdpath('data') .. '/mason/bin/' .. name
end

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

      dap.adapters.python = {
        type = 'executable',
        command = mason_bin('debugpy-adapter'),
      }
      dap.configurations.python = {
        { type = 'python', request = 'launch', name = 'Launch file', program = '${file}' },
      }

      dap.adapters['pwa-node'] = {
        type = 'server',
        host = 'localhost',
        port = '${port}',
        executable = { command = mason_bin('js-debug-adapter'), args = { '${port}' } },
      }
      local js = {
        { type = 'pwa-node', request = 'launch', name = 'Launch file',
          program = '${file}', cwd = '${workspaceFolder}' },
      }
      dap.configurations.javascript = js
      dap.configurations.typescript = js

      dap.adapters.bashdb = {
        type = 'executable',
        command = mason_bin('bash-debug-adapter'),
        name = 'bashdb',
      }
      dap.configurations.sh = {
        { type = 'bashdb', request = 'launch', name = 'Launch file',
          program = '${file}', cwd = '${fileDirname}', pathBashdb = '',
          pathBashdbLib = '', pathMkfifo = 'mkfifo', pathPkill = 'pkill',
          pathCat = 'cat', pathBash = 'bash', env = {}, args = {},
          showDebugOutput = false, terminalKind = 'integrated' },
      }
    end,
  },
}
