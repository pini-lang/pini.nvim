-- .pini 缓冲区默认启用 tree-sitter 高亮与折叠，缩进复用 nvim-treesitter 的查询入口。
vim.treesitter.start()
vim.wo[0][0].foldmethod = 'expr'
vim.wo[0][0].foldexpr = 'v:lua.vim.treesitter.foldexpr()'

if pcall(require, 'nvim-treesitter') then
  vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
end
