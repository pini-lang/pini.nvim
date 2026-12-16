-- LspProgress 事件钩子：记录 pini_lsp 的 $/progress 状态，供状态栏函数与后续进度接入使用。
-- 服务端尚未发送进度时保持空闲；事件按 (client_id, token) 合并，begin/report 更新、end 清除。
local M = {}

local active = {}

local function key_of(client_id, token)
  return tostring(client_id) .. ':' .. tostring(token)
end

--- 处理一次 LspProgress 事件；args.data 含 client_id 与 params（token、value）。
function M.handle(args)
  local data = args and args.data or {}
  local params = data.params or {}
  local value = params.value or {}
  local client_id = data.client_id
  local token = params.token
  if client_id == nil or token == nil then
    return
  end
  local key = key_of(client_id, token)
  local kind = value.kind
  if kind == 'begin' then
    active[key] = {
      client_id = client_id,
      token = token,
      title = value.title or '',
      message = value.message or '',
      percentage = value.percentage,
    }
  elseif kind == 'report' then
    local entry = active[key] or { client_id = client_id, token = token, title = '' }
    if value.title ~= nil then
      entry.title = value.title
    end
    if value.message ~= nil then
      entry.message = value.message
    end
    entry.percentage = value.percentage
    active[key] = entry
  elseif kind == 'end' then
    active[key] = nil
  end
end

--- 清除某个客户端的全部进度；client_id 为空时清除全部。
function M.clear(client_id)
  if client_id == nil then
    active = {}
    return
  end
  local prefix = tostring(client_id) .. ':'
  for key in pairs(active) do
    if key:sub(1, #prefix) == prefix then
      active[key] = nil
    end
  end
end

--- 当前活跃进度条目（按 token 排序）。
function M.items()
  local out = {}
  for _, entry in pairs(active) do
    out[#out + 1] = vim.deepcopy(entry)
  end
  table.sort(out, function(a, b)
    return tostring(a.token) < tostring(b.token)
  end)
  return out
end

--- 状态栏文本：无进度时返回空串，有进度时拼成「标题 百分比%」形式。
function M.statusline()
  local items = M.items()
  if #items == 0 then
    return ''
  end
  local parts = {}
  for _, item in ipairs(items) do
    local text = item.title ~= '' and item.title or 'pini'
    if item.percentage ~= nil then
      text = text .. ' ' .. tostring(item.percentage) .. '%'
    elseif item.message ~= nil and item.message ~= '' then
      text = text .. ' ' .. item.message
    end
    parts[#parts + 1] = text
  end
  return table.concat(parts, ' ')
end

return M
