-- 语义高亮开关：Pini 以 tree-sitter 高亮为主，接入 pini-lsp 时默认关闭内置语义记号。
-- 每个缓冲区用 `pini_semantic_tokens` 记偏好，按缓冲区能力过滤切换。
local M = {}

local VAR = 'pini_semantic_tokens'

local function resolve_bufnr(bufnr)
  if bufnr == nil or bufnr == 0 then
    return vim.api.nvim_get_current_buf()
  end
  return bufnr
end

local function apply(bufnr, enabled)
  if vim.lsp.semantic_tokens == nil then
    return
  end
  vim.lsp.semantic_tokens.enable(enabled, { bufnr = bufnr })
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
