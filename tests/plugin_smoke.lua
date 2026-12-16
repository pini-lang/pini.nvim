-- tests/plugin_smoke.lua — headless 插件冒烟：语义高亮默认关闭与按缓冲区开关、文件监视兜底补发变更。
local tests_dir = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h')
local plugin_dir = vim.fn.fnamemodify(tests_dir .. '/..', ':p'):gsub('/$', '')
local grammar_dir = vim.env.PINI_GRAMMAR_DIR or (plugin_dir .. '/../tree-sitter-pini')

local function fail(name, detail)
  io.stderr:write('neovim-plugin-smoke-fail ' .. name .. '：' .. tostring(detail) .. '\n')
  vim.cmd('cquit 1')
end

local function wait_until(timeout, predicate)
  return vim.wait(timeout, predicate, 20) == true
end

vim.opt.runtimepath:append(grammar_dir)
vim.opt.runtimepath:append(plugin_dir)
vim.cmd('filetype plugin indent on')
require('pini').setup()

local work = vim.uv.fs_realpath(vim.fn.tempname()) or vim.fn.tempname()
vim.fn.mkdir(work, 'p')
local logfile = work .. '/fake_lsp.log'
local script = tests_dir .. '/fake_lsp.py'
local main_file = work .. '/main.pini'
vim.fn.writefile({ '; 插件冒烟夹具' }, main_file)

local function read_log()
  local ok, lines = pcall(vim.fn.readfile, logfile)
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

local function count_method(method)
  local total = 0
  for _, message in ipairs(read_log()) do
    if message.method == method then
      total = total + 1
    end
  end
  return total
end

local function count_semantic_requests()
  local total = 0
  for _, message in ipairs(read_log()) do
    local method = message.method or ''
    if method:find('semanticTokens', 1, true) ~= nil then
      total = total + 1
    end
  end
  return total
end

local function latest_watch_changes()
  local latest = nil
  for _, message in ipairs(read_log()) do
    if message.method == 'workspace/didChangeWatchedFiles' then
      latest = message.params and message.params.changes or nil
    end
  end
  return latest
end

local function changes_has(changes, path, expected_type)
  if type(changes) ~= 'table' then
    return false
  end
  local uri = vim.uri_from_fname(path)
  for _, change in ipairs(changes) do
    if change.uri == uri and (expected_type == nil or change.type == expected_type) then
      return true
    end
  end
  return false
end

local cfg = vim.lsp.config['pini_lsp']
if type(cfg) ~= 'table' then
  fail('lsp-config', 'lsp/pini_lsp.lua 未被发现')
end
vim.lsp.config('pini_lsp', {
  cmd = { 'python3', script, logfile },
})

vim.cmd('edit ' .. vim.fn.fnameescape(main_file))
local buf = vim.api.nvim_get_current_buf()
if vim.bo.filetype ~= 'pini' then
  fail('filetype', '期望 pini，实得 ' .. tostring(vim.bo.filetype))
end
local merged = vim.tbl_extend('force', vim.lsp.config['pini_lsp'], { root_dir = work })
local client_id = vim.lsp.start(merged)
if client_id == nil then
  fail('client-start', 'vim.lsp.start 返回空')
end
local client = vim.lsp.get_client_by_id(client_id)
if client == nil then
  fail('client-start', '取不到客户端')
end
if not wait_until(3000, function()
  return client.initialized == true
end) then
  fail('initialized', 'initialize 超时')
end
if not wait_until(1000, function()
  return vim.lsp.semantic_tokens ~= nil
end) then
  fail('semantic-api', '缺少 vim.lsp.semantic_tokens')
end

-- 缺省关闭：附着后等待防抖窗口，期间不应出现语义记号请求。
vim.wait(600, function()
  return false
end, 20)
if count_semantic_requests() ~= 0 then
  fail('semantic-default-off', '默认关闭时仍请求了语义记号')
end
local semantic = require('pini').semantic_tokens()
if semantic.is_enabled(buf) then
  fail('semantic-default-off', '缓冲区偏好应为关闭')
end
if vim.fn.exists(':PiniRebuildIndex') ~= 2 then
  fail('commands', '缺 PiniRebuildIndex 用户命令')
end

-- 显式开启：按缓冲区启用后应发出语义记号请求。
vim.cmd('PiniSemanticTokens on')
if not semantic.is_enabled(buf) then
  fail('semantic-enable', '命令未打开缓冲区语义高亮开关')
end
if not wait_until(1000, function()
  return vim.lsp.semantic_tokens.is_enabled({ bufnr = buf }) == true
end) then
  fail('semantic-enable', '语义高亮能力未按缓冲区启用')
end
vim.lsp.semantic_tokens.force_refresh(buf)
if not wait_until(2000, function()
  return count_semantic_requests() > 0
end) then
  fail('semantic-enable', '开启后未发出语义记号请求')
end

-- 再次关闭：取消在途请求后计数不再增长。
vim.cmd('PiniSemanticTokens off')
if semantic.is_enabled(buf) then
  fail('semantic-disable', '命令未关闭缓冲区语义高亮开关')
end
if vim.lsp.semantic_tokens.is_enabled({ bufnr = buf }) then
  fail('semantic-disable', 'Neovim 语义高亮能力仍处于启用态')
end
vim.wait(400, function()
  return false
end, 20)
local after_off = count_semantic_requests()
vim.wait(600, function()
  return false
end, 20)
if count_semantic_requests() ~= after_off then
  fail('semantic-disable', '关闭后仍发出语义记号请求')
end

-- 进度钩子：合成 LspProgress 事件后状态栏文本出现进度，end 后清空。
local pini = require('pini')
if pini.progress_status() ~= '' then
  fail('progress-idle', '无进度时状态栏文本应为空：' .. pini.progress_status())
end
vim.api.nvim_exec_autocmds('LspProgress', {
  pattern = 'begin',
  modeline = false,
  data = {
    client_id = client.id,
    params = { token = 'pini/index', value = { kind = 'begin', title = 'Pini 索引', percentage = 20 } },
  },
})
if pini.progress_status():find('Pini 索引', 1, true) == nil or pini.progress_status():find('20%', 1, true) == nil then
  fail('progress-begin', 'begin 事件未进入状态栏文本：' .. pini.progress_status())
end
vim.api.nvim_exec_autocmds('LspProgress', {
  pattern = 'report',
  modeline = false,
  data = {
    client_id = client.id,
    params = { token = 'pini/index', value = { kind = 'report', percentage = 60 } },
  },
})
if pini.progress_status():find('60%', 1, true) == nil then
  fail('progress-report', 'report 事件未更新进度文本：' .. pini.progress_status())
end
vim.api.nvim_exec_autocmds('LspProgress', {
  pattern = 'end',
  modeline = false,
  data = { client_id = client.id, params = { token = 'pini/index', value = { kind = 'end' } } },
})
if pini.progress_status() ~= '' then
  fail('progress-end', 'end 事件未清空进度文本：' .. pini.progress_status())
end

-- 文件监视兜底：Linux 上由 LspAttach 自动起监视；其他平台用 force 在测试中启动。
local watch = require('pini').watch()
if watch.platform_enabled() then
  if not wait_until(1000, function()
    return watch.is_watching(work)
  end) then
    fail('watch-auto', 'Linux 上 LspAttach 未自动启动监视：' .. vim.inspect(watch.watched_roots()))
  end
else
  watch.start(work, { force = true })
end
if not watch.is_watching(work) then
  fail('watch-start', '根目录未被监视')
end
local new_file = work .. '/added.pini'
vim.fn.writefile({ '; 新建文件' }, new_file)
if not wait_until(2500, function()
  return changes_has(latest_watch_changes(), new_file, 1)
end) then
  fail('watch-create', '新建文件未送达创建事件：' .. vim.inspect(latest_watch_changes()))
end

vim.fn.writefile({ '; 修改文件' }, new_file)
if not wait_until(2500, function()
  local changes = latest_watch_changes()
  return changes_has(changes, new_file, 2)
end) then
  fail('watch-change', '修改文件未送达变更事件：' .. vim.inspect(latest_watch_changes()))
end

vim.fn.delete(new_file)
if not wait_until(2500, function()
  local changes = latest_watch_changes()
  return changes_has(changes, new_file, 3)
end) then
  fail('watch-delete', '删除文件未送达删除事件：' .. vim.inspect(latest_watch_changes()))
end

local ignored = work .. '/ignored.txt'
vim.fn.writefile({ 'ignored' }, ignored)
vim.wait(400, function()
  return false
end, 20)
if changes_has(latest_watch_changes(), ignored, nil) then
  fail('watch-filter', '非 Pini 文件不应触发监视事件')
end
local config_changed = work .. '/pini.toml'
vim.fn.writefile({ '[package]', 'name = "smoke"' }, config_changed)
if not wait_until(2500, function()
  return changes_has(latest_watch_changes(), config_changed, nil)
end) then
  fail('watch-manifest', '清单文件变更未送达：' .. vim.inspect(latest_watch_changes()))
end
watch.stop(work)
if watch.is_watching(work) then
  fail('watch-stop', '停止后仍在监视根目录')
end
vim.fn.delete(work, 'rf')

print('通过  Neovim 插件冒烟：语义高亮默认关闭与开关、Linux 文件监视兜底事件送达')
vim.cmd('qa!')
