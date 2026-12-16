-- tests/ts_indent_smoke.lua — nvim-treesitter main 缩进接线冒烟：indentexpr、locals 与 indents 查询。
local tests_dir = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h')
local plugin_dir = vim.fn.fnamemodify(tests_dir .. '/..', ':p'):gsub('/$', '')
local grammar_dir = vim.env.PINI_GRAMMAR_DIR or (plugin_dir .. '/../tree-sitter-pini')
local treesitter_dir = vim.env.PINI_TREESITTER_DIR or ''

local function fail(name, detail)
  io.stderr:write('neovim-ts-indent-smoke-fail ' .. name .. '：' .. tostring(detail) .. '\n')
  vim.cmd('cquit 1')
end

if treesitter_dir == '' or vim.fn.isdirectory(treesitter_dir) ~= 1 then
  fail('nvim-treesitter', '缺 PINI_TREESITTER_DIR 或目录不存在：' .. treesitter_dir)
end

vim.opt.runtimepath:append(grammar_dir)
vim.opt.runtimepath:append(plugin_dir)
vim.opt.runtimepath:append(treesitter_dir)
vim.cmd('filetype plugin indent on')
require('pini').setup()

local fixture = tests_dir .. '/fixtures/sample.pini'
vim.cmd('silent edit ' .. vim.fn.fnameescape(fixture))
local excerpt = tostring(vim.bo.indentexpr)
if excerpt:find('nvim-treesitter', 1, true) == nil then
  fail('indentexpr', 'ftplugin 未把 indentexpr 接到 nvim-treesitter：' .. excerpt)
end
if vim.treesitter.query.get('pini', 'locals') == nil then
  fail('locals', 'locals.scm 未加载')
end
if vim.treesitter.query.get('pini', 'indents') == nil then
  fail('indents', 'indents.scm 未加载')
end
local ok, indent = pcall(vim.fn.indent, 4)
if not ok or type(indent) ~= 'number' then
  fail('indent-eval', 'indentexpr 求值失败：' .. tostring(indent))
end
if indent <= 0 then
  fail('indent-value', '函数体缩进应大于 0，实得 ' .. tostring(indent))
end
print('通过  nvim-treesitter 缩进接线冒烟：indentexpr、locals 与 indents 查询可用')
vim.cmd('qa!')
