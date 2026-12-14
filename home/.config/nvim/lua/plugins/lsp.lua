-- Language servers the old AstroNvim setup had installed, managed by mason.
-- mason-lspconfig maps each lspconfig name to its mason package and
-- (v2) enables every installed server through vim.lsp.enable.
-- omnisharp is pinned: the registry's latest tag (v2.0.0) names release assets
-- that upstream no longer serves, so a plain install 404s.
local servers = {
  'ansiblels', 'bashls', 'cssls', 'html', 'jsonls', 'yamlls', 'eslint', 'vtsls',
  'pyright', 'omnisharp@v1.39.14', 'terraformls', 'helm_ls', 'prismals', 'graphql',
  'dockerls', 'docker_compose_language_service', 'gh_actions_ls',
  'markdown_oxide', 'mdx_analyzer', 'postgres_lsp', 'powershell_es', 'sqlls',
  'cspell_ls',
}

return {
  { 'mason-org/mason.nvim', lazy = false, opts = {} },
  {
    'mason-org/mason-lspconfig.nvim',
    lazy = false,
    dependencies = { 'mason-org/mason.nvim', 'neovim/nvim-lspconfig' },
    opts = { ensure_installed = servers, automatic_enable = true },
  },
  { 'neovim/nvim-lspconfig', lazy = false },
  {
    -- Non-LSP tools: formatters (conform) and debug adapters (nvim-dap).
    -- shfmt is left to the system package on every platform.
    'WhoIsSethDaniel/mason-tool-installer.nvim',
    lazy = false,
    dependencies = { 'mason-org/mason.nvim' },
    opts = {
      ensure_installed = {
        'prettier', 'sqlfmt', 'debugpy', 'js-debug-adapter', 'bash-debug-adapter',
      },
    },
  },
}
