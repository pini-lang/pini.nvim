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
  { 'string.interpolation', '${值}' },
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
if vim.wo.foldlevel ~= 99 or vim.fn.foldclosed(3) ~= -1 then
  fail('fold-open', '默认应展开折叠，实得 foldlevel=' .. tostring(vim.wo.foldlevel))
end

-- 复合类型声明不折叠：临时夹具里 struct 行应为 0 层，函数体行仍有折叠层级。
local work = vim.uv.fs_realpath(vim.fn.tempname()) or vim.fn.tempname()
vim.fn.mkdir(work, 'p')
local decl_file = work .. '/decl.pini'
vim.fn.writefile({
  '(点)',
  'x: I32 = 0',
  'y: I32 = 0',
  '',
  '取值::func(点: 点,) -> (I32,):',
  '    return 点.x',
}, decl_file)
vim.cmd('edit ' .. vim.fn.fnameescape(decl_file))
local decl_buf = vim.api.nvim_get_current_buf()
if vim.treesitter.foldexpr(1) ~= '0' or vim.treesitter.foldexpr(2) ~= '0' then
  fail('fold-decl', '复合类型声明不应折叠，实得 ' .. tostring(vim.treesitter.foldexpr(1)))
end
if vim.treesitter.foldexpr(5) == '0' or vim.treesitter.foldexpr(6) == '0' then
  fail('fold-code', '函数体代码块应可折叠')
end

-- @ 内建与类型值：@ 标点、内建名与 `Type` 内建类型各有着色捕获。
local at_file = work .. '/at.pini'
vim.fn.writefile({
  '字段相等::func(T: Type, a: T,) -> (Bool,):',
  '    unroll (名,) in @members(T):',
  '        if @field(a, 名) != 0:',
  '            return false',
  '    return true',
}, at_file)
vim.cmd('edit ' .. vim.fn.fnameescape(at_file))
local at_buf = vim.api.nvim_get_current_buf()
local at_tree = vim.treesitter.get_parser(at_buf, 'pini'):parse()[1]
local at_texts = {}
for id, node in query:iter_captures(at_tree:root(), at_buf) do
  local name = query.captures[id]
  at_texts[name] = at_texts[name] or {}
  at_texts[name][vim.treesitter.get_node_text(node, at_buf)] = true
end
local at_checks = {
  { 'function.builtin', 'members' },
  { 'function.builtin', 'field' },
  { 'punctuation.special', '@' },
  { 'type.builtin', 'Type' },
}
for _, item in ipairs(at_checks) do
  local capture, expected = item[1], item[2]
  if not (at_texts[capture] and at_texts[capture][expected]) then
    fail('highlight-at-' .. capture, '未捕获 ' .. expected)
  end
end
vim.fn.delete(work, 'rf')

print('通过  Neovim 高亮冒烟：关键字、类型、注释、插值捕获、@ 内建、折叠范围与默认展开')
