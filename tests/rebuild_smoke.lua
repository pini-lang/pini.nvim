-- tests/rebuild_smoke.lua — headless 索引交互冒烟：成功回执、防重入、超时与失败提示。
local tests_dir = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h')
local plugin_dir = vim.fn.fnamemodify(tests_dir .. '/..', ':p'):gsub('/$', '')
local grammar_dir = vim.env.PINI_GRAMMAR_DIR or (plugin_dir .. '/../tree-sitter-pini')

local function fail(name, detail)
  io.stderr:write('neovim-rebuild-smoke-fail ' .. name .. '：' .. tostring(detail) .. '\n')
  vim.cmd('cquit 1')
end

local function wait_until(timeout, predicate)
  return vim.wait(timeout, predicate, 20) == true
end

vim.opt.runtimepath:append(grammar_dir)
vim.opt.runtimepath:append(plugin_dir)
vim.cmd('filetype plugin indent on')
local pini = require('pini')
pini.setup()

local work = vim.uv.fs_realpath(vim.fn.tempname()) or vim.fn.tempname()
vim.fn.mkdir(work, 'p')
local logfile = work .. '/fake_lsp.log'
local script = tests_dir .. '/fake_lsp.py'
local main_file = work .. '/main.pini'
vim.fn.writefile({ '; 索引交互冒烟夹具' }, main_file)

local notices = {}
vim.notify = function(msg, level)
  notices[#notices + 1] = { msg = tostring(msg), level = level }
end

local function reset_notices()
  notices = {}
end

local function has_notice(substr)
  for _, item in ipairs(notices) do
    if item.msg:find(substr, 1, true) ~= nil then
      return item
    end
  end
  return nil
end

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

local function rebuild_request_count()
  local total = 0
  for _, message in ipairs(read_log()) do
    local params = message.params or {}
    if message.method == 'workspace/executeCommand' and params.command == 'pini.rebuildIndex' then
      total = total + 1
    end
  end
  return total
end

vim.lsp.config('pini_lsp', {
  cmd = { 'python3', script, logfile, '350' },
})
vim.cmd('edit ' .. vim.fn.fnameescape(main_file))
local buf = vim.api.nvim_get_current_buf()
local merged = vim.tbl_extend('force', vim.lsp.config['pini_lsp'], { root_dir = work })
local client_id = vim.lsp.start(merged)
if client_id == nil then
  fail('client-start', 'vim.lsp.start 返回空')
end
local client = vim.lsp.get_client_by_id(client_id)
if client == nil or not wait_until(3000, function()
  return client.initialized == true
end) then
  fail('initialized', 'initialize 超时')
end

-- 成功回执：含单元数、符号数与耗时，结束后清除在途状态。
reset_notices()
vim.cmd('PiniRebuildIndex')
if not pini.is_rebuilding() then
  fail('rebuild-start', '命令发出后应为进行中状态')
end
if not wait_until(3000, function()
  return not pini.is_rebuilding()
end) then
  fail('rebuild-finish', '索引请求未完成')
end
if rebuild_request_count() ~= 1 then
  fail('rebuild-request', '应只发出一次 pini.rebuildIndex，实得 ' .. tostring(rebuild_request_count()))
end
local done = has_notice('索引完成：2 单元 / 7 符号 / 12 ms')
if done == nil then
  fail('rebuild-result', '成功提示缺单元数、符号数或耗时：' .. vim.inspect(notices))
end

-- 防重入：进行中重复触发只提示，不并发堆积请求。
reset_notices()
local before = rebuild_request_count()
vim.cmd('PiniRebuildIndex')
vim.cmd('PiniRebuildIndex')
if has_notice('进行中') == nil and has_notice('忽略重复') == nil then
  fail('rebuild-reentry', '重复触发未提示进行中：' .. vim.inspect(notices))
end
if not wait_until(3000, function()
  return not pini.is_rebuilding()
end) then
  fail('rebuild-reentry-finish', '首次索引未完成')
end
vim.wait(150, function()
  return false
end, 20)
if rebuild_request_count() ~= before + 1 then
  fail('rebuild-reentry', '重复触发发出了额外请求：' .. tostring(rebuild_request_count() - before))
end

-- 超时：超时后清除在途状态并告警，迟到回执另作提示。
reset_notices()
pini.setup({ rebuild_timeout_ms = 150 })
local before_timeout = rebuild_request_count()
vim.cmd('PiniRebuildIndex')
if not wait_until(1000, function()
  return has_notice('索引超时') ~= nil
end) then
  fail('rebuild-timeout', '超时未提示：' .. vim.inspect(notices))
end
if pini.is_rebuilding() then
  fail('rebuild-timeout', '超时后在途状态未清除')
end
if not wait_until(1500, function()
  return has_notice('超时后回执') ~= nil
end) then
  fail('rebuild-late', '超时后的回执未提示：' .. vim.inspect(notices))
end
if rebuild_request_count() ~= before_timeout + 1 then
  fail('rebuild-timeout-request', '超时测试应只发一次请求')
end

-- 失败：服务端返回错误时提示失败并清除在途状态。
reset_notices()
pini.setup({ rebuild_timeout_ms = 600000 })
vim.fn.writefile({ '1' }, logfile .. '.fail')
vim.cmd('PiniRebuildIndex')
if not wait_until(3000, function()
  return has_notice('索引失败') ~= nil
end) then
  fail('rebuild-error', '失败未提示：' .. vim.inspect(notices))
end
if has_notice('模拟索引失败') == nil then
  fail('rebuild-error', '失败提示缺服务端错误信息：' .. vim.inspect(notices))
end
if pini.is_rebuilding() then
  fail('rebuild-error', '失败后在途状态未清除')
end
vim.fn.delete(logfile .. '.fail')
vim.fn.delete(work, 'rf')

print('通过  Neovim 索引交互冒烟：成功回执、防重入、超时与失败提示')
vim.cmd('qa!')
