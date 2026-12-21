-- .pini 缓冲区默认启用 tree-sitter 高亮与折叠，缩进复用 nvim-treesitter 的查询入口。
-- 缺 parser 时不抛错，由 :checkhealth pini 与编辑器提示修复路径。
local started = pcall(vim.treesitter.start)
if started then
  vim.wo[0][0].foldmethod = 'expr'
  vim.wo[0][0].foldexpr = 'v:lua.vim.treesitter.foldexpr()'
  -- 默认展开：折叠只作用于代码块，打开文件不被整段收起，按需再用 zc 折叠。
  vim.wo[0][0].foldlevel = 99
end

if pcall(require, 'nvim-treesitter') then
  vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
end
