local lazypath = vim.fn.stdpath('data') .. '/lazy/lazy.nvim'
if not vim.uv.fs_stat(lazypath) then
  vim.fn.system({ 'git', 'clone', '--filter=blob:none',
    'https://github.com/folke/lazy.nvim.git', '--branch=stable', lazypath })
end
vim.opt.rtp:prepend(lazypath)
-- lazy rewrites its lockfile on every install and update, and this config dir
-- is a link into the dotfiles checkout, so the live lockfile sits in the data
-- dir and the tracked lazy-lock.json only seeds it. A copy of the last seed
-- tells when the tracked pins changed, and then they replace the live file so
-- `:Lazy restore` follows the repo. To bump pins, copy the data-dir file back
-- over the tracked one.
local lockfile = vim.fn.stdpath('data') .. '/lazy-lock.json'
local seed = vim.fn.stdpath('data') .. '/lazy-lock.seed.json'
local tracked = vim.fn.stdpath('config') .. '/lazy-lock.json'
local function read(path)
  local f = io.open(path, 'rb')
  if not f then return nil end
  local text = f:read('*a')
  f:close()
  return text
end
local pins = read(tracked)
if pins and (not vim.uv.fs_stat(lockfile) or read(seed) ~= pins) then
  vim.fn.mkdir(vim.fn.stdpath('data'), 'p')
  -- The seed advances only after the live copy worked, or a failed copy
  -- would leave stale pins that later startups take for current.
  local ok, err = vim.uv.fs_copyfile(tracked, lockfile)
  if ok then
    ok, err = vim.uv.fs_copyfile(tracked, seed)
  end
  if not ok then
    vim.notify('nvim: could not refresh lazy-lock.json from the tracked pins: ' .. tostring(err), vim.log.levels.WARN)
  end
end
require('lazy').setup('plugins', {
  lockfile = lockfile,
  rocks = { enabled = false },  -- no plugin here needs luarocks; skips :checkhealth lazy errors for a missing hererocks
})  -- load every file in lua/plugins/
