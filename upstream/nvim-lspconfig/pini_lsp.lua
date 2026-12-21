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
  root_dir = function(bufnr, on_dir)
    local file = vim.api.nvim_buf_get_name(bufnr)
    if file == '' then
      on_dir(nil)
      return
    end
    local dir = vim.fs.dirname(vim.fs.normalize(file))
    local fallback = nil
    for _ = 1, 8 do
      local manifest = dir .. '/pini.toml'
      if vim.uv.fs_stat(manifest) ~= nil then
        if fallback == nil then
          fallback = dir
        end
        local ok, lines = pcall(vim.fn.readfile, manifest)
        if ok then
          for _, line in ipairs(lines) do
            if line:match('^%s*%[%s*workspace%s*%]') then
              on_dir(dir)
              return
            end
          end
        end
      end
      local parent = vim.fs.dirname(dir)
      if parent == nil or parent == dir or parent == '' then
        break
      end
      dir = parent
    end
    on_dir(fallback)
  end,
  settings = {
    pini = {
      autoIndex = false,
      profile = true,
      cache = true,
      cacheDir = '',
    },
  },
}
