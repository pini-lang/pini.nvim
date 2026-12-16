-- 语义高亮开关：Pini 以 tree-sitter 高亮为主，接入 pini-lsp 时默认关闭内置语义记号。
-- 每个缓冲区用 `pini_semantic_tokens` 记偏好，用户可按缓冲区开启或关闭。
local M = {}

local VAR = 'pini_semantic_tokens'

local function resolve_bufnr(bufnr)
  if bufnr == nil or bufnr == 0 then
    return vim.api.nvim_get_current_buf()
  end
  return bufnr
end

local function is_pini_client(client)
  return client ~= nil and (client.name == 'pini_lsp' or client.name == 'pini-lsp')
end

local function apply_per_buffer(bufnr, enabled)
  vim.lsp.semantic_tokens.enable(enabled, { bufnr = bufnr })
end

local function apply_legacy(bufnr, enabled)
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
    if is_pini_client(client) then
      local provider = client.server_capabilities.semanticTokensProvider
      if enabled then
        if provider == nil and client._pini_semantic_provider ~= nil then
          client.server_capabilities.semanticTokensProvider = client._pini_semantic_provider
          client._pini_semantic_provider = nil
        end
        if vim.lsp.semantic_tokens.start and client.server_capabilities.semanticTokensProvider ~= nil then
          pcall(vim.lsp.semantic_tokens.start, bufnr, client.id)
        end
      else
        if provider ~= nil then
          client._pini_semantic_provider = provider
          client.server_capabilities.semanticTokensProvider = nil
        end
        if vim.lsp.semantic_tokens.stop then
          pcall(vim.lsp.semantic_tokens.stop, bufnr, client.id)
        end
      end
    end
  end
end

local function apply(bufnr, enabled)
  if vim.lsp.semantic_tokens == nil then
    return
  end
  if vim.lsp._capability ~= nil then
    apply_per_buffer(bufnr, enabled)
  else
    apply_legacy(bufnr, enabled)
  end
end

--- 缓冲区是否启用了语义高亮；缺省关闭。
function M.is_enabled(bufnr)
  local target = resolve_bufnr(bufnr)
  return vim.b[target][VAR] == true
end

--- 开启缓冲区语义高亮。
function M.enable(bufnr)
  local target = resolve_bufnr(bufnr)
  vim.b[target][VAR] = true
  apply(target, true)
  return true
end

--- 关闭缓冲区语义高亮。
function M.disable(bufnr)
  local target = resolve_bufnr(bufnr)
  vim.b[target][VAR] = false
  apply(target, false)
  return false
end

--- 切换缓冲区语义高亮，返回切换后的状态。
function M.toggle(bufnr)
  local target = resolve_bufnr(bufnr)
  if M.is_enabled(target) then
    return M.disable(target)
  end
  return M.enable(target)
end

--- 附着回调：按缓冲区偏好应用语义高亮开关，缺省关闭。
function M.attach(bufnr)
  local target = resolve_bufnr(bufnr)
  local wanted = vim.b[target][VAR] == true
  apply(target, wanted)
  return wanted
end

return M
