-- Pini Neovim 插件入口：装配语义高亮开关、Linux 文件监视兜底与开关命令。
local M = {}

local setup_done = false

local function is_pini_client(client)
  return client ~= nil and (client.name == 'pini_lsp' or client.name == 'pini-lsp')
end

--- 注册自动命令与用户命令；由 plugin/pini.lua 调用，重复调用不叠加。
function M.setup()
  if setup_done then
    return M
  end
  setup_done = true
  local semantic = require('pini.semantic')
  local watch = require('pini.watch')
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
  vim.api.nvim_create_autocmd('VimLeavePre', {
    group = group,
    callback = function()
      watch.stop_all()
    end,
  })
  vim.api.nvim_create_user_command('PiniSemanticTokens', function(opts)
    local arg = opts.args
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
    local sent = false
    for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
      if is_pini_client(client) then
        sent = true
        client:request('workspace/executeCommand', {
          command = 'pini.rebuildIndex',
          arguments = {},
        }, function(err, result)
          if err ~= nil then
            vim.notify('Pini 索引失败：' .. vim.inspect(err), vim.log.levels.ERROR)
          elseif type(result) == 'table' then
            vim.notify(string.format('Pini 索引完成：%s 单元 / %s 符号 / %s ms',
              tostring(result.units), tostring(result.symbols), tostring(result.elapsedMs)))
          end
        end, 0)
      end
    end
    if not sent then
      vim.notify('当前缓冲区没有 pini_lsp 客户端', vim.log.levels.WARN)
    end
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

return M
