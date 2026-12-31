-- :checkhealth pini：检查 Neovim 版本、parser、四类查询、pini-lsp、命令与监视兜底。
-- 每项检查单独兜底，缺失依赖时给出可执行修复提示，不向上抛错。
local M = {}

local function health_api()
  return vim.health or require('vim.health')
end

local function check_neovim(h)
  local version = vim.version()
  local text = string.format('%d.%d.%d', version.major, version.minor, version.patch)
  if vim.fn.has('nvim-0.13') == 1 then
    h.ok('Neovim ' .. text .. ' 满足 0.13+ 要求')
  else
    h.error('Neovim ' .. text .. ' 低于 0.13', '升级到 Neovim 0.13 或更新版本')
  end
end

local function check_parser(h)
  local files = vim.api.nvim_get_runtime_file('parser/pini.*', true)
  local ok, loaded = pcall(vim.treesitter.language.add, 'pini')
  if not ok or not loaded then
    local detail = ok and '未找到可加载的 parser/pini.*' or tostring(loaded)
    h.error('pini parser 不可加载：' .. detail, {
      '在 tree-sitter-pini 仓执行 tree-sitter build --output parser/pini.so，并把该仓加入 runtimepath',
      '或按 nvim-treesitter 收录后的方式执行 :TSInstall pini',
      '运行 :checkhealth vim.treesitter 查看解析器搜索路径',
    })
    return
  end
  if #files == 0 then
    h.warn('pini parser 已加载但 runtimepath 中找不到 parser/pini.* 文件', '确认 parser 构建产物位于运行时目录')
  else
    h.ok('pini parser 可加载：' .. files[1])
  end
  local pcall_ok, parser = pcall(
    vim.treesitter.get_string_parser,
    'f::func(x: I32,) -> ():\n    let a: I32 = x\n    return\n',
    'pini'
  )
  if not pcall_ok then
    h.error(
      'pini parser 解析失败：' .. tostring(parser),
      '在 tree-sitter-pini 仓执行 tree-sitter build --output parser/pini.so 后重试'
    )
    return
  end
  local trees = parser:parse()
  if not trees or not trees[1] then
    h.error('pini parser 未产出语法树', '在 tree-sitter-pini 仓执行 tree-sitter build --output parser/pini.so 后重试')
    return
  end
  if trees[1]:root():has_error() then
    h.error('pini parser 解析合法样例带 ERROR/MISSING', '检查 tree-sitter-pini 的 grammar 与生成物是否同步更新')
  else
    h.ok('pini parser 可解析合法样例')
  end
end

local function check_queries(h)
  for _, name in ipairs({ 'highlights', 'folds', 'indents', 'locals' }) do
    local ok, query = pcall(vim.treesitter.query.get, 'pini', name)
    if not ok or query == nil then
      local detail = ok and '未找到查询文件' or tostring(query)
      h.error('查询 ' .. name .. ' 不可加载：' .. detail, {
        '确认 pini.nvim 在 runtimepath 中且 queries/pini/' .. name .. '.scm 存在',
        '若使用包管理器，检查插件是否被延迟加载或查询目录被屏蔽',
      })
    else
      h.ok('查询 ' .. name .. ' 可加载')
    end
  end
end

local function check_lsp_config(h)
  local ok, cfg = pcall(function()
    return vim.lsp.config['pini_lsp']
  end)
  if not ok or type(cfg) ~= 'table' then
    h.error('未发现 lsp/pini_lsp.lua 配置', {
      '确认 pini.nvim 在 runtimepath 中，Neovim 会按 lsp/<name>.lua 发现配置',
      '在 init.lua 中执行 vim.lsp.enable("pini_lsp")',
    })
    return
  end
  h.ok('lsp/pini_lsp.lua 配置可读取')
  if type(cfg.cmd) ~= 'table' or #cfg.cmd == 0 then
    h.error('pini_lsp.cmd 不是可执行命令列表', '在 init.lua 覆盖：vim.lsp.config("pini_lsp", { cmd = { "/path/to/pini-lsp" } })')
    return
  end
  local executable = cfg.cmd[1]
  if vim.fn.executable(executable) == 1 then
    h.ok('pini-lsp 可执行：' .. executable)
  else
    h.error('pini-lsp 不可执行：' .. tostring(executable), {
      '从 pini-bootstrap 构建后把 .build/release/bin 加入 PATH',
      '或在 init.lua 覆盖：vim.lsp.config("pini_lsp", { cmd = { "/path/to/pini-lsp" } })',
    })
  end
  local has_filetype = type(cfg.filetypes) == 'table' and vim.tbl_contains(cfg.filetypes, 'pini')
  if has_filetype then
    h.ok('pini_lsp.filetypes 含 pini')
  else
    h.warn('pini_lsp.filetypes 未包含 pini', '在 init.lua 覆盖 filetypes = { "pini" }')
  end
  local markers = type(cfg.root_markers) == 'table' and cfg.root_markers or {}
  if type(cfg.root_dir) == 'function' or vim.tbl_contains(markers, 'pini.toml') then
    h.ok('pini_lsp 根目录解析优先工作区清单 pini.toml')
  else
    h.warn('pini_lsp 未声明 pini.toml 根目录解析', '在 init.lua 覆盖 root_markers = { "pini.toml" }')
  end
  local settings = type(cfg.settings) == 'table' and cfg.settings.pini or nil
  if type(settings) == 'table' then
    h.info(
      'pini_lsp.settings.pini：autoIndex='
        .. tostring(settings.autoIndex)
        .. '，profile='
        .. tostring(settings.profile)
        .. '，cache='
        .. tostring(settings.cache)
        .. '，cacheDir='
        .. tostring(settings.cacheDir)
    )
  else
    h.warn('pini_lsp.settings.pini 未配置', '服务端缺省 autoIndex=false、profile=true；需要自动索引时再显式开启')
  end
end

local function check_commands(h)
  if vim.fn.exists(':PiniRebuildIndex') == 2 then
    h.ok('用户命令 :PiniRebuildIndex 已注册')
  else
    h.warn('用户命令 :PiniRebuildIndex 未注册', '确认 plugin/pini.lua 被加载，或手动执行 require("pini").setup()')
  end
  if vim.fn.exists(':PiniSemanticTokens') == 2 then
    h.ok('用户命令 :PiniSemanticTokens 已注册')
  else
    h.warn('用户命令 :PiniSemanticTokens 未注册', '确认 plugin/pini.lua 被加载，或手动执行 require("pini").setup()')
  end
end

local function check_semantic(h)
  if vim.lsp.semantic_tokens == nil then
    h.error('Neovim 缺少 vim.lsp.semantic_tokens', '升级到 Neovim 0.13+')
    return
  end
  local ok, semantic = pcall(require, 'pini.semantic')
  if not ok then
    h.error('语义高亮模块不可加载：' .. tostring(semantic), '确认 pini.nvim 在 runtimepath 中且文件完整')
    return
  end
  local bufnr = vim.api.nvim_get_current_buf()
  local enabled = semantic.is_enabled(bufnr)
  h.info('语义高亮当前缓冲区状态：' .. (enabled and '已开启' or '缺省关闭'))
  h.ok('语义高亮开关模块可用，可用 :PiniSemanticTokens on/off/toggle 切换')
end

local function check_watch(h)
  local ok, watch = pcall(require, 'pini.watch')
  if not ok then
    h.error('文件监视模块不可加载：' .. tostring(watch), '确认 pini.nvim 在 runtimepath 中且文件完整')
    return
  end
  if watch.platform_enabled() then
    local roots = watch.watched_roots()
    if #roots == 0 then
      h.info('Linux 文件监视尚未启动（附着 pini_lsp 后按工作区根目录自动启动）')
    else
      h.ok('Linux 文件监视根目录：' .. table.concat(roots, ', '))
    end
    for _, message in ipairs(watch.errors()) do
      h.warn('文件监视失败记录：' .. message, '检查目录权限与 inotify 句柄上限；可临时用 :PiniRebuildIndex 手动重建')
    end
  else
    h.info('当前平台不启用插件文件监视兜底（Neovim 内置客户端已动态登记文件事件）')
  end
end

local function check_treesitter_extras(h)
  local ok = pcall(require, 'nvim-treesitter')
  if ok then
    h.ok('nvim-treesitter 可用，ftplugin 会把 indentexpr 接到其缩进入口')
  else
    h.info('未安装 nvim-treesitter（可选）：核心高亮与折叠不受影响，缩进查询需其 indentexpr 接线')
  end
end

--- 健康检查入口：由 :checkhealth pini 调用。
function M.check()
  local h = health_api()
  h.start('pini.nvim')
  check_neovim(h)
  check_parser(h)
  check_queries(h)
  check_lsp_config(h)
  check_commands(h)
  check_semantic(h)
  check_watch(h)
  check_treesitter_extras(h)
end

return M
