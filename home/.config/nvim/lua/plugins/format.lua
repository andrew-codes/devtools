return {
  {
    'stevearc/conform.nvim',
    event = 'BufWritePre',
    opts = {
      formatters_by_ft = {
        javascript = { 'prettier' }, typescript = { 'prettier' },
        javascriptreact = { 'prettier' }, typescriptreact = { 'prettier' },
        json = { 'prettier' }, jsonc = { 'prettier' }, yaml = { 'prettier' },
        css = { 'prettier' }, html = { 'prettier' }, markdown = { 'prettier' },
        sh = { 'shfmt' }, bash = { 'shfmt' },
        sql = { 'sqlfmt' },
      },
      format_on_save = { timeout_ms = 3000, lsp_format = 'never' },
    },
  },
}
