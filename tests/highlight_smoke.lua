-- tests/highlight_smoke.lua — headless Neovim 冒烟：加载 parser 与四类查询，核对关键字、类型、注释、插值捕获。
local tests_dir = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h')
local plugin_dir = vim.fn.fnamemodify(tests_dir .. '/..', ':p'):gsub('/$', '')
local grammar_dir = vim.env.PINI_GRAMMAR_DIR or (plugin_dir .. '/../tree-sitter-pini')

local function fail(name, detail)
  io.stderr:write('neovim-smoke-fail ' .. name .. '：' .. tostring(detail) .. '\n')
  vim.cmd('cquit 1')
end

vim.opt.runtimepath:append(grammar_dir)
vim.opt.runtimepath:append(plugin_dir)
vim.cmd('filetype plugin indent on')
local fixture = tests_dir .. '/fixtures/sample.pini'
vim.cmd('edit ' .. vim.fn.fnameescape(fixture))
local buf = vim.api.nvim_get_current_buf()
if vim.bo.filetype ~= 'pini' then
  fail('filetype', '期望 pini，实得 ' .. tostring(vim.bo.filetype))
end
if vim.treesitter.highlighter.active[buf] == nil then
  fail('treesitter', 'ftplugin 未挂载高亮器')
end

local parser = vim.treesitter.get_parser(buf, 'pini')
if parser == nil then
  fail('parser', '取不到 pini 解析器')
end
local tree = parser:parse()[1]
local query = vim.treesitter.query.get('pini', 'highlights')
if query == nil then
  fail('highlight-query', 'highlights.scm 未加载')
end
local seen = {}
local texts = {}
for id, node in query:iter_captures(tree:root(), buf) do
  local name = query.captures[id]
  seen[name] = (seen[name] or 0) + 1
  texts[name] = texts[name] or {}
  texts[name][vim.treesitter.get_node_text(node, buf)] = true
end

local checks = {
  { 'keyword', 'func' },
  { 'type', 'I32' },
  { 'comment', '; 行注释' },
  { 'comment.documentation', '# 文档注释' },
  { 'string.interpolation', '\\(值)' },
}
for _, item in ipairs(checks) do
  local capture, expected = item[1], item[2]
  if not (texts[capture] and texts[capture][expected]) then
    fail('highlight-' .. capture, '未捕获 ' .. expected)
  end
end
for _, name in ipairs({ 'folds', 'indents', 'locals' }) do
  if vim.treesitter.query.get('pini', name) == nil then
    fail('query-' .. name, name .. '.scm 未加载')
  end
end
if vim.treesitter.foldexpr(3) == '0' then
  fail('fold', '函数块未产出折叠层级')
end

print('通过  Neovim 高亮冒烟：关键字、类型、注释、插值捕获与四类查询可用')
