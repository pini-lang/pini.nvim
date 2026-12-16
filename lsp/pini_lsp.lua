---@type vim.lsp.Config
return {
  cmd = { 'pini-lsp' },
  filetypes = { 'pini' },
  root_markers = { 'pini.toml' },
  settings = {
    pini = {
      autoIndex = false,
      profile = true,
    },
  },
}
