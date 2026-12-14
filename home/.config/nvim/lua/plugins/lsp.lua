-- Language servers the old AstroNvim setup had installed, managed by mason.
-- mason-lspconfig maps each lspconfig name to its mason package. Only the
-- servers listed here are enabled, not everything mason has ever installed.
-- omnisharp is pinned: the registry's latest tag (v2.0.0) names release assets
-- that upstream no longer serves, so a plain install 404s.
local servers = {
  'ansiblels', 'bashls', 'cssls', 'html', 'jsonls', 'yamlls', 'eslint', 'vtsls',
  'pyright', 'omnisharp@v1.39.14', 'terraformls', 'helm_ls', 'prismals', 'graphql',
  'dockerls', 'docker_compose_language_service', 'gh_actions_ls',
  'markdown_oxide', 'mdx_analyzer', 'postgres_lsp', 'powershell_es', 'sqlls',
  'cspell_ls',
}

local enabled = vim.tbl_map(function(s) return (s:gsub('@.*$', '')) end, servers)

return {
  {
    'mason-org/mason.nvim',
    lazy = false,
    opts = {},
    config = function(_, opts)
      require('mason').setup(opts)
      -- sql-language-server's unpinned npm install resolves
      -- vscode-languageserver-protocol 3.18, whose export map no longer exposes
      -- the subpath the server requires, so it crashes at launch on any
      -- current Node. Pin the protocol package inside the server's own tree
      -- (3.17.5, the version Homebrew's build pins).
      require('mason-registry'):on('package:install:success', function(pkg)
        if pkg.name ~= 'sqlls' then return end
        local npm = vim.fn.has('win32') == 1 and { 'cmd', '/c', 'npm' } or { 'npm' }
        vim.system(vim.list_extend(npm, {
          'install', '--no-save', '--no-package-lock', '--omit=dev',
          'vscode-languageserver-protocol@3.17.5',
        }), { cwd = pkg:get_install_path() .. '/node_modules/sql-language-server' })
      end)
    end,
  },
  {
    'mason-org/mason-lspconfig.nvim',
    lazy = false,
    dependencies = { 'mason-org/mason.nvim', 'neovim/nvim-lspconfig' },
    opts = { ensure_installed = servers, automatic_enable = enabled },  -- an allow-list: unlisted installs stay off
    config = function(_, opts)
      -- The omnisharp build mason ships targets .NET 6; the SDK in home.nix is
      -- newer, so let it run on the newest installed runtime.
      vim.lsp.config('omnisharp', { cmd_env = { DOTNET_ROLL_FORWARD = 'Major' } })
      require('mason-lspconfig').setup(opts)
    end,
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
