local lazypath = vim.fn.stdpath('data') .. '/lazy/lazy.nvim'
if not vim.uv.fs_stat(lazypath) then
  vim.fn.system({ 'git', 'clone', '--filter=blob:none',
    'https://github.com/folke/lazy.nvim.git', '--branch=stable', lazypath })
end
vim.opt.rtp:prepend(lazypath)
-- lazy rewrites its lockfile on every install and update, and this config dir
-- is a link into the dotfiles checkout, so the live lockfile sits in the data
-- dir and the tracked lazy-lock.json only seeds it. To bump pins, copy the
-- data-dir file back over the tracked one.
local lockfile = vim.fn.stdpath('data') .. '/lazy-lock.json'
local tracked = vim.fn.stdpath('config') .. '/lazy-lock.json'
if not vim.uv.fs_stat(lockfile) and vim.uv.fs_stat(tracked) then
  vim.fn.mkdir(vim.fn.stdpath('data'), 'p')
  vim.uv.fs_copyfile(tracked, lockfile)
end
require('lazy').setup('plugins', {
  lockfile = lockfile,
  rocks = { enabled = false },  -- no plugin here needs luarocks; skips :checkhealth lazy errors for a missing hererocks
})  -- load every file in lua/plugins/
