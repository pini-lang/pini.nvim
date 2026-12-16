-- 把 .pini 注册为 pini 文件类型，供 ftplugin、LSP 与 tree-sitter 挂载。
vim.filetype.add({
  extension = {
    pini = 'pini',
  },
})
