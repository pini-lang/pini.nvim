-- tests/health_smoke.lua — headless 健康检查冒烟：完整环境通过，缺失环境给出修复提示不抛错。
local tests_dir = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h')
local plugin_dir = vim.fn.fnamemodify(tests_dir .. '/..', ':p'):gsub('/$', '')
local grammar_dir = vim.env.PINI_GRAMMAR_DIR or (plugin_dir .. '/../tree-sitter-pini')
local mode = vim.env.PINI_HEALTH_MODE or 'full'

local function fail(name, detail)
  io.stderr:write('neovim-health-smoke-fail ' .. name .. '：' .. tostring(detail) .. '\n')
  vim.cmd('cquit 1')
end

local work = vim.uv.fs_realpath(vim.fn.tempname()) or vim.fn.tempname()
vim.fn.mkdir(work, 'p')

local function make_stub_lsp(dir)
  local path = dir .. '/pini-lsp'
  vim.fn.writefile({ '#!/bin/sh', 'exit 0' }, path)
  vim.fn.setfperm(path, 'rwxr-xr-x')
end

local function read_health_output()
  vim.cmd('checkhealth pini')
  vim.wait(3000, function()
    local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    return #lines > 1
  end, 20)
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  return table.concat(lines, '\n')
end

if mode == 'missing' then
  -- 只提供插件运行模块与 lsp 配置，不放 parser、queries 与可执行文件，验证降级提示。
  local rt = work .. '/runtime'
  vim.fn.mkdir(rt .. '/lua/pini', 'p')
  vim.fn.mkdir(rt .. '/plugin', 'p')
  vim.fn.mkdir(rt .. '/lsp', 'p')
  for _, name in ipairs({ 'health.lua', 'init.lua', 'semantic.lua', 'watch.lua', 'progress.lua' }) do
    local lines = vim.fn.readfile(plugin_dir .. '/lua/pini/' .. name)
    vim.fn.writefile(lines, rt .. '/lua/pini/' .. name)
  end
  local plugin_lines = vim.fn.readfile(plugin_dir .. '/plugin/pini.lua')
  vim.fn.writefile(plugin_lines, rt .. '/plugin/pini.lua')
  local lsp_lines = vim.fn.readfile(plugin_dir .. '/lsp/pini_lsp.lua')
  vim.fn.writefile(lsp_lines, rt .. '/lsp/pini_lsp.lua')
  vim.opt.runtimepath:append(rt)
  local empty_bin = work .. '/empty-bin'
  vim.fn.mkdir(empty_bin, 'p')
  vim.env.PATH = empty_bin
  vim.cmd('filetype plugin indent on')
  require('pini').setup()
  local output = read_health_output()
  for _, hint in ipairs({
    'tree-sitter build',
    'queries/pini/highlights.scm',
    'pini-lsp 不可执行',
    'vim.lsp.config("pini_lsp"',
  }) do
    if output:find(hint, 1, true) == nil then
      fail('missing-hint', '缺修复提示「' .. hint .. '」：\n' .. output)
    end
  end
  print('通过  Neovim 健康检查冒烟（缺失环境）：给出 parser、查询与 pini-lsp 修复提示')
else
  local bin_dir = work .. '/bin'
  vim.fn.mkdir(bin_dir, 'p')
  make_stub_lsp(bin_dir)
  vim.env.PATH = bin_dir .. ':' .. vim.env.PATH
  vim.opt.runtimepath:append(grammar_dir)
  vim.opt.runtimepath:append(plugin_dir)
  vim.cmd('filetype plugin indent on')
  require('pini').setup()
  local output = read_health_output()
  for _, forbidden in ipairs({ '❌ ERROR', 'ERROR' }) do
    if output:find(forbidden, 1, true) ~= nil then
      -- checkhealth 标题含 Summary 字段，仅在行首出现 ERROR 才判失败；逐行核对。
      for _, line in ipairs(vim.split(output, '\n')) do
        if line:find('ERROR', 1, true) ~= nil then
          fail('full-error', '完整环境出现 ERROR：' .. line .. '\n' .. output)
        end
      end
    end
  end
  for _, expected in ipairs({
    'Neovim',
    'pini parser 可加载',
    '查询 highlights 可加载',
    'lsp/pini_lsp.lua 配置可读取',
    'pini-lsp 可执行',
    ':PiniRebuildIndex 已注册',
    '语义高亮开关模块可用',
    'cache=true',
    'cacheDir=',
  }) do
    if output:find(expected, 1, true) == nil then
      fail('full-expected', '缺健康检查通过项「' .. expected .. '」：\n' .. output)
    end
  end
  print('通过  Neovim 健康检查冒烟（完整环境）：parser、查询、pini-lsp、命令与原生命令正常')
end

vim.fn.delete(work, 'rf')
vim.cmd('qa!')
