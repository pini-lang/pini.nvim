---@brief
--- Pini language server (`pini-lsp`).
---
--- `pini-lsp` ships with the Pini bootstrap compiler toolchain
--- (https://github.com/pini-lang/pini-bootstrap). Build it from the
--- repository and put `.build/release/bin` on your `PATH`.
---@type vim.lsp.Config
return {
  cmd = { 'pini-lsp' },
  filetypes = { 'pini' },
  root_markers = { 'pini.toml' },
  settings = {
    pini = {
      autoIndex = false,
      profile = true,
      cache = true,
      cacheDir = '',
    },
  },
}
