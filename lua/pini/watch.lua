-- Linux 文件监视兜底：内置客户端在 Linux 不声明动态登记，插件按工作区补发变更通知。
-- 每个根目录记录目录事件句柄、已知 Pini 文件、防抖队列与定时器；事件合并后齐发一条通知。
local uv = vim.uv or vim.loop
local M = {}

local states = {}

local EXCLUDED_DIRS = {
  ['.git'] = true,
  ['.hg'] = true,
  ['.svn'] = true,
  ['.build'] = true,
  ['.cache'] = true,
  ['node_modules'] = true,
  ['dist'] = true,
}

local function normalize(path)
  local ok, out = pcall(vim.fs.normalize, path)
  if ok and type(out) == 'string' then
    return (out:gsub('/$', ''))
  end
  return (path:gsub('/$', ''))
end

local function is_pini_file(name)
  return name == 'pini.toml' or name:match('%.pini$') ~= nil
end

local function is_pini_client(client)
  return client ~= nil and (client.name == 'pini_lsp' or client.name == 'pini-lsp')
end

local function uri_of(path)
  return vim.uri_from_fname(path)
end

--- 向绑定到该根目录的 pini-lsp 客户端发送文件变更通知。
function M.notify_clients(changes, root)
  for _, client in ipairs(vim.lsp.get_clients()) do
    if is_pini_client(client) and client.initialized then
      local client_root = type(client.root_dir) == 'string' and normalize(client.root_dir) or ''
      if client_root == '' or client_root == root then
        pcall(client.notify, client, 'workspace/didChangeWatchedFiles', { changes = changes })
      end
    end
  end
end

local function flush(state)
  state.timer = nil
  local uris = {}
  for uri in pairs(state.pending) do
    uris[#uris + 1] = uri
  end
  table.sort(uris)
  local changes = {}
  for _, uri in ipairs(uris) do
    changes[#changes + 1] = { uri = uri, type = state.pending[uri] }
  end
  state.pending = {}
  if #changes == 0 then
    return
  end
  if M.on_changes ~= nil then
    M.on_changes(changes, state.root)
    return
  end
  M.notify_clients(changes, state.root)
end

local function queue_change(state, path, change_type)
  state.pending[uri_of(path)] = change_type
  if state.timer ~= nil then
    return
  end
  local timer = uv.new_timer()
  state.timer = timer
  timer:start(100, 0, function()
    timer:stop()
    timer:close()
    vim.schedule(function()
      if not state.closed and state.timer == timer then
        flush(state)
      end
    end)
  end)
end

local scan_dir

local function on_fs_event(state, dir, filename, events)
  local full = normalize(dir .. '/' .. filename)
  local stat = uv.fs_stat(full)
  if stat ~= nil and stat.type == 'directory' then
    if events ~= nil and events.rename and state.dirs[full] == nil and not EXCLUDED_DIRS[filename] then
      scan_dir(state, full)
    end
    return
  end
  if is_pini_file(filename) then
    if stat ~= nil then
      local change_type = state.files[full] and 2 or 1
      state.files[full] = true
      queue_change(state, full, change_type)
    else
      state.files[full] = nil
      queue_change(state, full, 3)
    end
    return
  end
  if stat == nil and state.dirs[full] ~= nil then
    local handle = state.dirs[full]
    state.dirs[full] = nil
    if handle ~= nil and not handle:is_closing() then
      handle:stop()
      handle:close()
    end
  end
end

local function watch_dir(state, dir)
  if state.dirs[dir] ~= nil then
    return
  end
  local handle = uv.new_fs_event()
  if handle == nil then
    return
  end
  state.dirs[dir] = handle
  local ok = handle:start(dir, {}, function(err, filename, events)
    if err ~= nil or filename == nil then
      return
    end
    vim.schedule(function()
      if state.closed then
        return
      end
      on_fs_event(state, dir, filename, events or {})
    end)
  end)
  if not ok then
    state.dirs[dir] = nil
    handle:close()
  end
end

scan_dir = function(state, dir)
  watch_dir(state, dir)
  local scanner = uv.fs_scandir(dir)
  if scanner == nil then
    return
  end
  while true do
    local name, kind = uv.fs_scandir_next(scanner)
    if name == nil then
      break
    end
    local full = dir .. '/' .. name
    if kind == 'directory' then
      if not EXCLUDED_DIRS[name] then
        scan_dir(state, full)
      end
    elseif kind == 'file' or kind == 'link' then
      if kind == 'file' and is_pini_file(name) then
        state.files[full] = true
      end
    elseif kind == nil then
      local stat = uv.fs_stat(full)
      if stat ~= nil then
        if stat.type == 'directory' then
          if not EXCLUDED_DIRS[name] then
            scan_dir(state, full)
          end
        elseif stat.type == 'file' and is_pini_file(name) then
          state.files[full] = true
        end
      end
    end
  end
end

--- 平台判定：仅在 Linux 启用自动兜底。
function M.platform_enabled()
  return vim.fn.has('linux') == 1
end

--- 启动根目录监视；已监视原样返回，opts.force 可越过平台判定供测试使用。
function M.start(root, opts)
  opts = opts or {}
  if not opts.force and not M.platform_enabled() then
    return nil
  end
  if type(root) ~= 'string' or #root == 0 then
    return nil
  end
  local key = normalize(root)
  if states[key] ~= nil then
    return states[key]
  end
  local state = {
    root = key,
    dirs = {},
    files = {},
    pending = {},
    timer = nil,
    closed = false,
  }
  states[key] = state
  scan_dir(state, key)
  return state
end

--- 停止根目录监视并释放句柄与定时器。
function M.stop(root)
  if type(root) ~= 'string' or #root == 0 then
    return
  end
  local key = normalize(root)
  local state = states[key]
  if state == nil then
    return
  end
  state.closed = true
  states[key] = nil
  if state.timer ~= nil then
    local timer = state.timer
    state.timer = nil
    if not timer:is_closing() then
      timer:stop()
      timer:close()
    end
  end
  for _, handle in pairs(state.dirs) do
    if handle ~= nil and not handle:is_closing() then
      handle:stop()
      handle:close()
    end
  end
  state.dirs = {}
end

--- 停止全部根目录监视。
function M.stop_all()
  for key in pairs(states) do
    M.stop(key)
  end
end

--- 根目录是否已在监视。
function M.is_watching(root)
  if type(root) ~= 'string' then
    return false
  end
  return states[normalize(root)] ~= nil
end

return M
