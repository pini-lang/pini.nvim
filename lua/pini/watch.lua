-- Linux 文件监视兜底：内置客户端在 Linux 不声明动态登记，插件按工作区补发变更通知。
-- 每个根目录记录目录事件句柄、已知 Pini 文件、防抖队列与定时器；事件合并后齐发一条通知。
local uv = vim.uv or vim.loop
local M = {}

local states = {}
local module_errors = {}
local MAX_ERRORS = 20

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

-- 记录监视失败：状态内保留全部错误，首次失败提示一次，不抛错也不中断其余目录。
local function record_error(state, message)
  if state ~= nil then
    state.errors[#state.errors + 1] = message
  else
    module_errors[#module_errors + 1] = message
    if #module_errors > MAX_ERRORS then
      table.remove(module_errors, 1)
    end
  end
  if state == nil or not state.warned then
    if state ~= nil then
      state.warned = true
    end
    vim.notify('Pini 文件监视：' .. message, vim.log.levels.WARN)
  end
end

--- 向绑定到该根目录的 pini-lsp 客户端发送文件变更通知。
function M.notify_clients(changes, root)
  for _, client in ipairs(vim.lsp.get_clients()) do
    if is_pini_client(client) and client.initialized then
      local client_root = type(client.root_dir) == 'string' and normalize(client.root_dir) or ''
      if client_root ~= '' and client_root == root then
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
  if state.closed then
    return
  end
  local uri = uri_of(path)
  -- 新建后同窗口内的写入仍按创建上报，避免创建事件被变更覆盖。
  if state.pending[uri] == 1 and change_type == 2 then
    return
  end
  state.pending[uri] = change_type
  if state.timer ~= nil then
    return
  end
  local timer = uv.new_timer()
  if timer == nil then
    flush(state)
    return
  end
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

local function close_handle(handle)
  if handle ~= nil and not handle:is_closing() then
    handle:stop()
    handle:close()
  end
end

-- 清理被删除目录及其子目录的句柄，并把已知 Pini 文件记为删除事件。
local function prune_dir(state, path)
  local prefix = path .. '/'
  local removed = {}
  for dir in pairs(state.dirs) do
    if dir == path or dir:sub(1, #prefix) == prefix then
      removed[#removed + 1] = dir
    end
  end
  for _, dir in ipairs(removed) do
    local handle = state.dirs[dir]
    state.dirs[dir] = nil
    close_handle(handle)
  end
  for file in pairs(state.files) do
    if file:sub(1, #prefix) == prefix then
      state.files[file] = nil
      queue_change(state, file, 3)
    end
  end
end

local function on_fs_event(state, dir, filename, events)
  local full = normalize(dir .. '/' .. filename)
  local stat = uv.fs_stat(full)
  if stat ~= nil and stat.type == 'directory' then
    if state.dirs[full] == nil and not EXCLUDED_DIRS[filename] then
      scan_dir(state, full, true)
    end
    return
  end
  if is_pini_file(filename) then
    if stat ~= nil then
      local existed = state.files[full] ~= nil
      state.files[full] = true
      queue_change(state, full, existed and 2 or 1)
    elseif state.files[full] ~= nil then
      state.files[full] = nil
      queue_change(state, full, 3)
    end
    return
  end
  if stat == nil then
    prune_dir(state, full)
  end
end

local function watch_dir(state, dir)
  if state.closed or state.dirs[dir] ~= nil then
    return
  end
  local handle = uv.new_fs_event()
  if handle == nil then
    record_error(state, '无法创建目录监视句柄：' .. dir .. '（可能 inotify 句柄耗尽）')
    return
  end
  local ok, start_err = handle:start(dir, {}, function(err, filename, events)
    if err ~= nil then
      vim.schedule(function()
        if not state.closed then
          record_error(state, '目录监视报错：' .. dir .. ' ' .. tostring(err))
        end
      end)
      return
    end
    if filename == nil then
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
    close_handle(handle)
    record_error(state, '目录监视启动失败：' .. dir .. ' ' .. tostring(start_err))
    return
  end
  state.dirs[dir] = handle
end

scan_dir = function(state, dir, notify_new)
  watch_dir(state, dir)
  local scanner = uv.fs_scandir(dir)
  if scanner == nil then
    if uv.fs_stat(dir) ~= nil then
      record_error(state, '目录无法读取：' .. dir)
    end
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
        scan_dir(state, full, notify_new)
      end
    elseif kind == 'file' or kind == 'link' then
      if kind == 'file' and is_pini_file(name) then
        if state.files[full] == nil then
          state.files[full] = true
          if notify_new then
            queue_change(state, full, 1)
          end
        end
      end
    elseif kind == nil then
      local stat = uv.fs_stat(full)
      if stat ~= nil then
        if stat.type == 'directory' then
          if not EXCLUDED_DIRS[name] then
            scan_dir(state, full, notify_new)
          end
        elseif stat.type == 'file' and is_pini_file(name) then
          if state.files[full] == nil then
            state.files[full] = true
            if notify_new then
              queue_change(state, full, 1)
            end
          end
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
  local stat = uv.fs_stat(key)
  if stat == nil or stat.type ~= 'directory' then
    record_error(nil, '监视根目录不存在或不是目录：' .. key)
    return nil
  end
  local state = {
    root = key,
    dirs = {},
    files = {},
    pending = {},
    timer = nil,
    closed = false,
    warned = false,
    errors = {},
  }
  states[key] = state
  scan_dir(state, key, false)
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
    close_handle(timer)
  end
  for _, handle in pairs(state.dirs) do
    close_handle(handle)
  end
  state.dirs = {}
end

--- 停止全部根目录监视。
function M.stop_all()
  local keys = {}
  for key in pairs(states) do
    keys[#keys + 1] = key
  end
  table.sort(keys)
  for _, key in ipairs(keys) do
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

--- 当前受监视的根目录列表（已排序）。
function M.watched_roots()
  local out = {}
  for key in pairs(states) do
    out[#out + 1] = key
  end
  table.sort(out)
  return out
end

--- 监视失败记录：当前活跃根的失败与启动期失败合并返回。
function M.errors()
  local out = {}
  for _, message in ipairs(module_errors) do
    out[#out + 1] = message
  end
  local keys = {}
  for key in pairs(states) do
    keys[#keys + 1] = key
  end
  table.sort(keys)
  for _, key in ipairs(keys) do
    for _, message in ipairs(states[key].errors) do
      out[#out + 1] = message
    end
  end
  return out
end

return M
