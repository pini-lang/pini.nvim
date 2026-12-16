-- Pini Neovim 插件入口：装配语义高亮开关、文件监视兜底、显式索引命令与进度钩子。
local M = {}

local config = {
  rebuild_timeout_ms = 600000,
}

local setup_done = false
local rebuild = {
  pending = false,
  remaining = 0,
  generation = 0,
}

local function is_pini_client(client)
  return client ~= nil and (client.name == 'pini_lsp' or client.name == 'pini-lsp')
end

local function notify(msg, level)
  vim.notify('Pini：' .. msg, level or vim.log.levels.INFO)
end

local function format_result(result)
  if type(result) ~= 'table' then
    return '索引完成'
  end
  return string.format(
    '索引完成：%s 单元 / %s 符号 / %s ms',
    tostring(result.units or '?'),
    tostring(result.symbols or '?'),
    tostring(result.elapsedMs or '?')
  )
end

local function pini_clients(bufnr)
  local out = {}
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
    if is_pini_client(client) then
      out[#out + 1] = client
    end
  end
  return out
end

local function start_rebuild(bufnr, clients)
  local generation = rebuild.generation + 1
  rebuild.generation = generation
  rebuild.pending = true
  rebuild.remaining = #clients
  notify(string.format('索引开始（%s 个客户端）', tostring(#clients)), vim.log.levels.INFO)
  local timeout_ms = tonumber(config.rebuild_timeout_ms) or 600000
  if timeout_ms > 0 then
    vim.defer_fn(function()
      if rebuild.generation == generation and rebuild.pending then
        rebuild.pending = false
        rebuild.remaining = 0
        notify(
          string.format('索引超时：%s 秒未收到回执；服务端仍可能在执行', tostring(math.floor(timeout_ms / 1000))),
          vim.log.levels.WARN
        )
      end
    end, timeout_ms)
  end
  for _, client in ipairs(clients) do
    client:request('workspace/executeCommand', {
      command = 'pini.rebuildIndex',
      arguments = {},
    }, function(err, result)
      local timed_out = not (rebuild.generation == generation and rebuild.pending)
      local suffix = timed_out and '（超时后回执）' or ''
      if err ~= nil then
        local detail = type(err) == 'table' and (err.message or vim.inspect(err)) or tostring(err)
        notify('索引失败：' .. tostring(detail) .. suffix, vim.log.levels.ERROR)
      else
        notify(format_result(result) .. suffix, vim.log.levels.INFO)
      end
      if rebuild.generation == generation and rebuild.pending then
        rebuild.remaining = rebuild.remaining - 1
        if rebuild.remaining <= 0 then
          rebuild.pending = false
          rebuild.remaining = 0
        end
      end
    end, bufnr)
  end
end

--- 触发当前缓冲区的显式重建索引；进行中重复触发只提示不发送，返回是否发送成功。
function M.rebuild_index(bufnr)
  local target = bufnr
  if target == nil or target == 0 then
    target = vim.api.nvim_get_current_buf()
  end
  local clients = pini_clients(target)
  if #clients == 0 then
    notify('当前缓冲区没有 pini_lsp 客户端', vim.log.levels.WARN)
    return false
  end
  if rebuild.pending then
    notify('索引正在执行中，忽略重复请求', vim.log.levels.WARN)
    return false
  end
  start_rebuild(target, clients)
  return true
end

--- 是否有显式索引请求在途。
function M.is_rebuilding()
  return rebuild.pending
end

--- 注册自动命令与用户命令；由 plugin/pini.lua 调用，重复调用只更新配置不叠加。
function M.setup(opts)
  if type(opts) == 'table' and opts.rebuild_timeout_ms ~= nil then
    local value = tonumber(opts.rebuild_timeout_ms)
    if value ~= nil then
      config.rebuild_timeout_ms = value
    end
  end
  if setup_done then
    return M
  end
  setup_done = true
  local semantic = require('pini.semantic')
  local watch = require('pini.watch')
  local progress = require('pini.progress')
  local group = vim.api.nvim_create_augroup('pini_plugin', { clear = true })
  vim.api.nvim_create_autocmd('LspAttach', {
    group = group,
    callback = function(args)
      local client = vim.lsp.get_client_by_id(args.data.client_id)
      if not is_pini_client(client) then
        return
      end
      semantic.attach(args.buf)
      if watch.platform_enabled() then
        local root = client.root_dir
        if type(root) == 'string' and #root > 0 then
          watch.start(root)
        end
      end
    end,
  })
  vim.api.nvim_create_autocmd('LspProgress', {
    group = group,
    callback = function(args)
      local data = args.data or {}
      local client = vim.lsp.get_client_by_id(data.client_id)
      if not is_pini_client(client) then
        return
      end
      progress.handle(args)
    end,
  })
  vim.api.nvim_create_autocmd('VimLeavePre', {
    group = group,
    callback = function()
      watch.stop_all()
      progress.clear()
    end,
  })
  vim.api.nvim_create_user_command('PiniSemanticTokens', function(opts_cmd)
    local arg = opts_cmd.args
    if arg == '' or arg == 'toggle' then
      semantic.toggle(0)
    elseif arg == 'on' or arg == 'enable' then
      semantic.enable(0)
    elseif arg == 'off' or arg == 'disable' then
      semantic.disable(0)
    else
      vim.notify('PiniSemanticTokens 只接受 on / off / toggle', vim.log.levels.ERROR)
    end
  end, {
    nargs = '?',
    complete = function()
      return { 'on', 'off', 'toggle' }
    end,
    desc = '切换当前 Pini 缓冲区的语义高亮开关',
  })
  vim.api.nvim_create_user_command('PiniRebuildIndex', function()
    M.rebuild_index(0)
  end, {
    desc = '触发 pini-lsp 显式重建索引',
  })
  return M
end

--- 语义高亮开关模块。
function M.semantic_tokens()
  return require('pini.semantic')
end

--- 文件监视兜底模块。
function M.watch()
  return require('pini.watch')
end

--- 进度钩子模块。
function M.progress()
  return require('pini.progress')
end

--- 状态栏进度文本：无进度时为空串，可直接放进 lualine/statusline。
function M.progress_status()
  return require('pini.progress').statusline()
end

--- 当前插件配置副本。
function M.config()
  return vim.deepcopy(config)
end

return M
