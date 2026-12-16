-- tests/corpus_smoke.lua — 语料级 headless Neovim 冒烟：不启动 pini-lsp，遍历合法语料检查解析树与展示层。
local tests_dir = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h')
local plugin_dir = vim.fn.fnamemodify(tests_dir .. '/..', ':p'):gsub('/$', '')
local grammar_dir = vim.env.PINI_GRAMMAR_DIR or (plugin_dir .. '/../tree-sitter-pini')
local list_path = vim.env.PINI_CORPUS_LIST
local current_file = ''

local function fail(name, detail)
  local suffix = current_file ~= '' and (' [' .. current_file .. ']') or ''
  io.stderr:write('neovim-corpus-smoke-fail ' .. name .. suffix .. '：' .. tostring(detail) .. '\n')
  vim.cmd('cquit 1')
end

if list_path == nil or vim.fn.filereadable(list_path) ~= 1 then
  fail('list', '缺语料清单 PINI_CORPUS_LIST')
end

vim.opt.runtimepath:append(grammar_dir)
vim.opt.runtimepath:append(plugin_dir)
vim.cmd('filetype plugin indent on')

for _, name in ipairs({ 'highlights', 'folds', 'indents', 'locals' }) do
  local ok, query = pcall(vim.treesitter.query.get, 'pini', name)
  if not ok or query == nil then
    fail('query-' .. name, '查询不可加载：' .. tostring(query))
  end
end

local function find_error(node)
  if node:type() == 'ERROR' or node:missing() then
    return node
  end
  for child in node:iter_children() do
    local found = find_error(child)
    if found ~= nil then
      return found
    end
  end
  return nil
end

local function find_node(node, wanted)
  if node:type() == wanted then
    return node
  end
  for child in node:iter_children() do
    local found = find_node(child, wanted)
    if found ~= nil then
      return found
    end
  end
  return nil
end

-- 错误恢复正对照：故意写坏语法，解析树必须出现 ERROR/MISSING，否则冒烟判失败。
local negative = vim.api.nvim_create_buf(false, true)
vim.api.nvim_buf_set_lines(negative, 0, -1, false, { 'f|func() -> ():', '    @@@' })
local neg_ok, neg_parser = pcall(vim.treesitter.get_parser, negative, 'pini')
if not neg_ok or neg_parser == nil then
  fail('parser', '解析器不可用：' .. tostring(neg_parser))
end
local neg_trees = neg_parser:parse()
if not neg_trees[1] or not neg_trees[1]:root():has_error() then
  fail('error-control', '错误恢复失明：坏语法未产出 ERROR/MISSING')
end
vim.api.nvim_buf_delete(negative, { force = true })

local files = vim.fn.readfile(list_path)
local checked = 0
local fold_checked = false
local started = vim.uv.hrtime()

for _, file in ipairs(files) do
  if file ~= '' then
    current_file = file
    local edit_ok, edit_err = pcall(vim.cmd, 'silent edit ' .. vim.fn.fnameescape(file))
    if not edit_ok then
      fail('open', '打开失败：' .. tostring(edit_err))
    end
    local buf = vim.api.nvim_get_current_buf()
    if vim.bo[buf].filetype ~= 'pini' then
      fail('filetype', '期望 pini，实得 ' .. tostring(vim.bo[buf].filetype))
    end
    if vim.treesitter.highlighter.active[buf] == nil then
      fail('highlighter', 'tree-sitter 高亮器未挂载')
    end
    local parser_ok, parser = pcall(vim.treesitter.get_parser, buf, 'pini')
    if not parser_ok or parser == nil then
      fail('parser', '取不到 pini 解析器：' .. tostring(parser))
    end
    local trees = parser:parse()
    if not trees[1] then
      fail('parse', '解析未产出语法树')
    end
    if trees[1]:root():has_error() then
      local err = find_error(trees[1]:root())
      local detail = '语法树带 ERROR/MISSING'
      if err ~= nil then
        local row, col = err:start()
        local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ''
        detail = string.format('第 %d 行第 %d 列 %s：%s', row + 1, col + 1, err:type(), line)
      end
      fail('syntax', detail)
    end
    if not fold_checked then
      local func = find_node(trees[1]:root(), 'function_declaration')
      if func ~= nil then
        local start_row, _, end_row = func:range()
        if end_row > start_row then
          local found_fold = false
          for lnum = start_row + 2, end_row + 1 do
            if vim.treesitter.foldexpr(lnum) ~= '0' then
              found_fold = true
              break
            end
          end
          if not found_fold then
            fail('fold', '代表函数块未产出折叠层级')
          end
          fold_checked = true
        end
      end
    end
    checked = checked + 1
    pcall(vim.cmd, 'silent bwipeout!')
  end
end
current_file = ''

if checked == 0 then
  fail('corpus', '语料清单为空')
end
if not fold_checked then
  fail('fold', '语料中未找到可核对折叠层级的函数声明')
end

-- 代表夹具：核对关键字、类型、注释、文档注释与插值捕获。
local fixture = tests_dir .. '/fixtures/sample.pini'
vim.cmd('silent edit ' .. vim.fn.fnameescape(fixture))
local sample_buf = vim.api.nvim_get_current_buf()
local sample_parser = vim.treesitter.get_parser(sample_buf, 'pini')
local sample_tree = sample_parser:parse()[1]
local query = vim.treesitter.query.get('pini', 'highlights')
local texts = {}
for id, node in query:iter_captures(sample_tree:root(), sample_buf) do
  local name = query.captures[id]
  texts[name] = texts[name] or {}
  texts[name][vim.treesitter.get_node_text(node, sample_buf)] = true
end
for _, item in ipairs({
  { 'keyword', 'func' },
  { 'type', 'I32' },
  { 'comment', '; 行注释' },
  { 'comment.documentation', '# 文档注释' },
  { 'string.interpolation', '\\(值)' },
}) do
  local capture, expected = item[1], item[2]
  if not (texts[capture] and texts[capture][expected]) then
    fail('highlight-' .. capture, '未捕获 ' .. expected)
  end
end
if vim.treesitter.foldexpr(3) == '0' then
  fail('fold-fixture', '夹具函数块未产出折叠层级')
end

local elapsed_ms = (vim.uv.hrtime() - started) / 1e6
print(string.format('通过  语料级 Neovim 冒烟：%d 个合法文件无 ERROR/MISSING，耗时 %.0f ms', checked, elapsed_ms))
vim.cmd('qa!')
