-- tests/watch_smoke.lua — headless 监视兜底冒烟：自动启动、子目录、排除目录、多根路由、停止清理与失败降级。
local tests_dir = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h')
local plugin_dir = vim.fn.fnamemodify(tests_dir .. '/..', ':p'):gsub('/$', '')
local grammar_dir = vim.env.PINI_GRAMMAR_DIR or (plugin_dir .. '/../tree-sitter-pini')

local function fail(name, detail)
  io.stderr:write('neovim-watch-smoke-fail ' .. name .. '：' .. tostring(detail) .. '\n')
  vim.cmd('cquit 1')
end

local function wait_until(timeout, predicate)
  return vim.wait(timeout, predicate, 20) == true
end

vim.opt.runtimepath:append(grammar_dir)
vim.opt.runtimepath:append(plugin_dir)
vim.cmd('filetype plugin indent on')
require('pini').setup()

local notices = {}
vim.notify = function(msg, level)
  notices[#notices + 1] = { msg = tostring(msg), level = level }
end

local function has_notice(substr)
  for _, item in ipairs(notices) do
    if item.msg:find(substr, 1, true) ~= nil then
      return item
    end
  end
  return nil
end

local work = vim.uv.fs_realpath(vim.fn.tempname()) or vim.fn.tempname()
vim.fn.mkdir(work, 'p')
local work1 = work .. '/根一'
local work2 = work .. '/根二'
vim.fn.mkdir(work1, 'p')
vim.fn.mkdir(work2, 'p')
local script = tests_dir .. '/fake_lsp.py'
local log1 = work .. '/fake1.log'
local log2 = work .. '/fake2.log'
local main1 = work1 .. '/main.pini'
local main2 = work2 .. '/main.pini'
vim.fn.writefile({ '; 根一夹具' }, main1)
vim.fn.writefile({ '; 根二夹具' }, main2)

local function read_log(path)
  local ok, lines = pcall(vim.fn.readfile, path)
  if not ok or type(lines) ~= 'table' then
    return {}
  end
  local out = {}
  for _, line in ipairs(lines) do
    local ok_decode, message = pcall(vim.json.decode, line)
    if ok_decode and type(message) == 'table' then
      out[#out + 1] = message
    end
  end
  return out
end

local function ever_changed(path, logpath, expected_type)
  local uri = vim.uri_from_fname(path)
  for _, message in ipairs(read_log(logpath)) do
    if message.method == 'workspace/didChangeWatchedFiles' then
      local changes = message.params and message.params.changes or {}
      for _, change in ipairs(changes) do
        if change.uri == uri and (expected_type == nil or change.type == expected_type) then
          return true
        end
      end
    end
  end
  return false
end

local function wait_changed(logpath, path, expected_type, timeout)
  return wait_until(timeout or 3000, function()
    return ever_changed(path, logpath, expected_type)
  end)
end

local function start_client(file, logpath, root)
  vim.lsp.config('pini_lsp', {
    cmd = { 'python3', script, logpath },
  })
  vim.cmd('edit ' .. vim.fn.fnameescape(file))
  local buf = vim.api.nvim_get_current_buf()
  local merged = vim.tbl_extend('force', vim.lsp.config['pini_lsp'], { root_dir = root })
  local client_id = vim.lsp.start(merged)
  if client_id == nil then
    fail('client-start', 'vim.lsp.start 返回空：' .. root)
  end
  local client = vim.lsp.get_client_by_id(client_id)
  if client == nil or not wait_until(3000, function()
    return client.initialized == true
  end) then
    fail('initialized', 'initialize 超时：' .. root)
  end
  return client, buf
end

local watch = require('pini').watch()
local client1 = start_client(main1, log1, work1)
if watch.platform_enabled() then
  if not wait_until(1000, function()
    return watch.is_watching(work1)
  end) then
    fail('watch-auto', 'Linux 上 LspAttach 未自动启动根一监视：' .. vim.inspect(watch.watched_roots()))
  end
else
  watch.start(work1, { force = true })
end
if not watch.is_watching(work1) then
  fail('watch-start', '根一未进入监视')
end

-- 新建子目录：目录创建后写入的 Pini 文件应送达创建事件。
local subdir = work1 .. '/子树'
vim.fn.mkdir(subdir, 'p')
vim.wait(300, function()
  return false
end, 20)
local nested = subdir .. '/嵌套.pini'
vim.fn.writefile({ '; 子树文件' }, nested)
if not wait_changed(log1, nested, 1) then
  fail('watch-subdir', '新建子目录内的 Pini 文件未送达创建事件')
end

-- 排除目录：.git 内的文件不应触发事件。
local gitdir = work1 .. '/.git'
vim.fn.mkdir(gitdir, 'p')
local hidden = gitdir .. '/hidden.pini'
vim.fn.writefile({ '; 排除目录' }, hidden)
vim.wait(450, function()
  return false
end, 20)
if ever_changed(hidden, log1, nil) then
  fail('watch-exclude', '.git 目录内文件不应触发监视事件')
end

-- 多根多客户端路由：根二的事件只发给根二客户端，根一反之。
local client2 = start_client(main2, log2, work2)
if watch.platform_enabled() then
  if not wait_until(1000, function()
    return watch.is_watching(work2)
  end) then
    fail('watch-auto-second', 'Linux 上第二个根目录未自动启动监视')
  end
else
  watch.start(work2, { force = true })
end
if not watch.is_watching(work2) then
  fail('watch-start-second', '根二未进入监视')
end
vim.fn.writefile({ '; 根一夹具', '; 修改一' }, main1)
if not wait_changed(log1, main1, 2) then
  fail('watch-route-root1', '根一修改未送达根一客户端')
end
vim.wait(300, function()
  return false
end, 20)
if ever_changed(main1, log2, nil) then
  fail('watch-route-leak', '根一事件被误发给根二客户端')
end
vim.fn.writefile({ '; 根二夹具', '; 修改二' }, main2)
if not wait_changed(log2, main2, 2) then
  fail('watch-route-root2', '根二修改未送达根二客户端')
end
vim.wait(300, function()
  return false
end, 20)
if ever_changed(main2, log1, nil) then
  fail('watch-route-leak2', '根二事件被误发给根一客户端')
end
if not client1.initialized or not client2.initialized then
  fail('clients', '两个客户端未保持初始化状态')
end

-- 停止清理：停止根一后不再送达事件，根列表同步移除。
watch.stop(work1)
if watch.is_watching(work1) then
  fail('watch-stop', '停止后根一仍在监视')
end
local after_stop = work1 .. '/停止后.pini'
vim.fn.writefile({ '; 停止后' }, after_stop)
vim.wait(450, function()
  return false
end, 20)
if ever_changed(after_stop, log1, nil) then
  fail('watch-stop-events', '停止监视后仍送达事件')
end

-- 启动失败：不存在目录不抛错、记录可读错误并给出提示。
local missing = work .. '/不存在的根'
local start_ok = pcall(watch.start, missing, { force = true })
if not start_ok then
  fail('watch-failure', '监视不存在的根目录抛出错误')
end
if watch.is_watching(missing) then
  fail('watch-failure', '不存在的根目录不应进入监视')
end
if #watch.errors() == 0 then
  fail('watch-failure', '启动失败未记录错误')
end
local warned = has_notice('Pini 文件监视')
if warned == nil then
  fail('watch-failure-warn', '启动失败未给出可读告警')
end
watch.stop_all()
if #watch.watched_roots() ~= 0 then
  fail('watch-stop-all', 'stop_all 后仍有根目录在监视')
end

vim.fn.delete(work, 'rf')
print('通过  Neovim 监视兜底冒烟：自动启动、子目录、排除目录、多根路由、停止清理与失败降级')
vim.cmd('qa!')
