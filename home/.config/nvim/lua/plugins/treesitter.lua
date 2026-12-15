local langs = {
  'markdown', 'markdown_inline', 'javascript', 'typescript', 'tsx',
  'html', 'css', 'json', 'yaml', 'lua', 'bash', 'nix',
}

return {
  {
    'nvim-treesitter/nvim-treesitter',
    branch = 'main',  -- master is frozen and doesn't support nvim 0.12+
    build = ':TSUpdate',
    lazy = false,
    config = function()
      require('nvim-treesitter').install(langs)
      local wanted = {}
      for _, l in ipairs(langs) do wanted[l] = true end
      -- Compound filetypes such as 'yaml.ansible' and 'yaml.docker-compose'
      -- (set so their language servers match) must keep their base parser.
      vim.api.nvim_create_autocmd('FileType', {
        callback = function(ev)
          for part in ev.match:gmatch('[^.]+') do
            if wanted[part] then
              vim.treesitter.start(ev.buf, part)
              return
            end
          end
        end,
      })
    end,
  },
  {
    'davidmh/mdx.nvim',
    dependencies = { 'nvim-treesitter/nvim-treesitter' },
    lazy = false,  -- must load eagerly: it's what teaches nvim the .mdx filetype exists
  },
}
