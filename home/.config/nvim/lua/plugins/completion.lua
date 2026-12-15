return {
  {
    'L3MON4D3/LuaSnip',
    version = 'v2.*',
    lazy = true,
    dependencies = { 'rafamadriz/friendly-snippets' },
    config = function() require('luasnip.loaders.from_vscode').lazy_load() end,
  },
  {
    'saghen/blink.cmp',
    version = '1.*',  -- tagged releases ship the prebuilt fuzzy-matcher binary
    event = { 'InsertEnter', 'CmdlineEnter' },
    dependencies = { 'L3MON4D3/LuaSnip' },
    opts = {
      keymap = { preset = 'default' },  -- <C-y> accepts, <C-space> opens, <C-e> closes
      snippets = { preset = 'luasnip' },
      sources = { default = { 'lsp', 'path', 'snippets', 'buffer' } },
    },
  },
}
