-- tests/root_dir_smoke.lua — headless 根目录冒烟：优先工作区清单，退回包根，无清单为空根。
local tests_dir = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h')
local plugin_dir = vim.fn.fnamemodify(tests_dir .. '/..', ':p'):gsub('/$', '')

local function fail(name, detail)
  io.stderr:write('neovim-root-dir-smoke-fail ' .. name .. '：' .. tostring(detail) .. '\n')
  vim.cmd('cquit 1')
end

vim.opt.runtimepath:append(plugin_dir)
vim.cmd('filetype plugin indent on')
local cfg = vim.lsp.config['pini_lsp']
if type(cfg) ~= 'table' or type(cfg.root_dir) ~= 'function' then
  fail('config', 'lsp/pini_lsp.lua 缺 root_dir 函数')
end

local work = vim.uv.fs_realpath(vim.fn.tempname()) or vim.fn.tempname()
vim.fn.mkdir(work .. '/ws/pkg/src/api', 'p')
vim.fn.writefile({ '[workspace]', 'members = ["pkg"]' }, work .. '/ws/pini.toml')
vim.fn.writefile({ '[package]', 'name = "pkg"' }, work .. '/ws/pkg/pini.toml')
vim.fn.writefile({ '; fixture' }, work .. '/ws/pkg/src/api/main.pini')
vim.fn.mkdir(work .. '/solo', 'p')
vim.fn.writefile({ '[package]', 'name = "solo"' }, work .. '/solo/pini.toml')
vim.fn.writefile({ '; fixture' }, work .. '/solo/main.pini')
vim.fn.mkdir(work .. '/loose', 'p')
vim.fn.writefile({ '; fixture' }, work .. '/loose/main.pini')

local function root_of(path)
  vim.cmd('edit ' .. vim.fn.fnameescape(path))
  local result = nil
  local called = false
  cfg.root_dir(vim.api.nvim_get_current_buf(), function(dir)
    called = true
    result = dir
  end)
  return called, result
end

local function real(path)
  return vim.uv.fs_realpath(path) or path
end
local called, root = root_of(work .. '/ws/pkg/src/api/main.pini')
if not called or root ~= real(work .. '/ws') then
  fail('workspace', '包内文件应升到工作区根，实得：' .. tostring(root))
end
called, root = root_of(work .. '/solo/main.pini')
if not called or root ~= real(work .. '/solo') then
  fail('package', '单包应退回包根，实得：' .. tostring(root))
end
called, root = root_of(work .. '/loose/main.pini')
if not called or root ~= nil then
  fail('loose', '无清单文件应为空根，实得：' .. tostring(root))
end
vim.fn.delete(work, 'rf')
print('通过  Neovim 根目录冒烟：工作区清单优先、单包退回包根、无清单为空根')
vim.cmd('qa!')
