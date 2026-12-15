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
enabled = vim.tbl_filter(function(s) return s ~= 'sqlls' end, enabled)

local M = {}

-- sql-language-server's unpinned npm install resolves
-- vscode-languageserver-protocol 3.18, whose export map no longer exposes the
-- subpath the server requires, so it crashes at launch on any current Node.
-- Pin the protocol package inside the server's own tree (3.17.5, the version
-- Homebrew's build pins), and only start the server once the pin is in place,
-- for fresh installs and for copies installed before the pin existed.
function M.enable_sqlls(pkg)
  local dir = pkg:get_install_path() .. '/node_modules/sql-language-server'
  local function pinned()
    local f = io.open(dir .. '/node_modules/vscode-languageserver-protocol/package.json')
    if not f then return false end
    local ok, json = pcall(vim.json.decode, f:read('*a'))
    f:close()
    return ok and json.version == '3.17.5'
  end
  -- vim.lsp.enable attaches already-open buffers itself once nvim has started.
  local function enable() vim.lsp.enable('sqlls') end
  if pinned() then return enable() end
  local npm = vim.fn.has('win32') == 1 and { 'cmd', '/c', 'npm' } or { 'npm' }
  vim.system(vim.list_extend(npm, {
    'install', '--no-save', '--no-package-lock', '--omit=dev',
    'vscode-languageserver-protocol@3.17.5',
  }), { cwd = dir }, vim.schedule_wrap(function(res)
    if res.code == 0 and pinned() then
      enable()
    else
      vim.notify('sqlls not started: pinning vscode-languageserver-protocol failed\n' .. (res.stderr or ''), vim.log.levels.WARN)
    end
  end))
end

return {
  {
    'mason-org/mason.nvim',
    lazy = false,
    opts = {},
    config = function(_, opts)
      require('mason').setup(opts)
      -- sqlls is not in mason-lspconfig's allow-list: it is enabled by
      -- `enable_sqlls` once the pin below is in place.
      local registry = require('mason-registry')
      registry:on('package:install:success', function(pkg)
        if pkg.name == 'sqlls' then M.enable_sqlls(pkg) end
      end)
      vim.schedule(function()
        if registry.is_installed('sqlls') then M.enable_sqlls(registry.get_package('sqlls')) end
      end)
    end,
  },
  {
    'mason-org/mason-lspconfig.nvim',
    lazy = false,
    dependencies = { 'mason-org/mason.nvim', 'neovim/nvim-lspconfig' },
    opts = { ensure_installed = servers, automatic_enable = enabled },  -- an allow-list: unlisted installs stay off
    config = function(_, opts)
      -- Neovim detects compose files as plain yaml, which the compose server's
      -- filetype list ('yaml.docker-compose') never matches.
      -- Ansible and Helm files, likewise, are 'yaml' (or nothing) to Neovim but
      -- 'yaml.ansible' and 'helm' to their servers.
      -- Files directly inside the directories gh_actions_ls accepts as roots
      -- keep plain yaml, so a workflow named playbook.yml or compose.yml still
      -- reaches the workflow server.
      local function outside_workflows(ft)
        return function(path)
          local parent = vim.fs.dirname(path)
          for _, d in ipairs({ '.github', '.forgejo', '.gitea' }) do
            if vim.endswith(parent, '/' .. d .. '/workflows') then return end
          end
          return ft
        end
      end
      local function in_chart(ft)
        return function(path) if vim.fs.root(path, 'Chart.yaml') then return ft end end
      end
      vim.filetype.add({
        filename = {
          ['docker-compose.yml'] = outside_workflows('yaml.docker-compose'),
          ['docker-compose.yaml'] = outside_workflows('yaml.docker-compose'),
          ['compose.yml'] = outside_workflows('yaml.docker-compose'),
          ['compose.yaml'] = outside_workflows('yaml.docker-compose'),
          ['playbook.yml'] = outside_workflows('yaml.ansible'),
          ['playbook.yaml'] = outside_workflows('yaml.ansible'),
        },
        pattern = {
          ['.*/playbooks/.*%.ya?ml'] = outside_workflows('yaml.ansible'),
          ['.*/roles/.-/tasks/.*%.ya?ml'] = outside_workflows('yaml.ansible'),
          ['.*/roles/.-/handlers/.*%.ya?ml'] = outside_workflows('yaml.ansible'),
          ['.*/roles/.-/defaults/.*%.ya?ml'] = outside_workflows('yaml.ansible'),
          ['.*/roles/.-/vars/.*%.ya?ml'] = outside_workflows('yaml.ansible'),
          -- Helm: Neovim has no detection of its own; only inside a chart.
          ['.*/templates/.*%.ya?ml'] = in_chart('helm'),
          ['.*/templates/.*%.tpl'] = in_chart('helm'),
          ['.*/values[^/]*%.ya?ml'] = function(path)
            if vim.uv.fs_stat(vim.fs.dirname(path) .. '/Chart.yaml') then return 'yaml.helm-values' end
          end,
        },
      })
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
      -- The bash adapter is not registered on native Windows (see debug.lua).
      ensure_installed = vim.list_extend(
        { 'prettier', 'sqlfmt', 'debugpy', 'js-debug-adapter' },
        vim.fn.has('win32') == 1 and {} or { 'bash-debug-adapter' }
      ),
    },
  },
}
