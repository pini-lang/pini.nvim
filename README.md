# pini.nvim

Pini 语言的 Neovim 插件：`.pini` 文件类型识别、tree-sitter 高亮与折叠、`pini-lsp` 的 LSP 配置、语义高亮开关、显式索引交互与 Linux 文件监视兜底。语义能力由 `pini-lsp` 提供，单文件展示能力由 `tree-sitter-pini` 的 parser 与查询提供。

## 目录

| 路径 | 内容 |
| --- | --- |
| `ftdetect/pini.lua` | 把 `.pini` 注册为 `pini` 文件类型 |
| `ftplugin/pini.lua` | 启用 tree-sitter 高亮与折叠，缩进复用 nvim-treesitter；缺 parser 时不抛错 |
| `plugin/pini.lua` | 插件加载入口，调用 `require('pini').setup()` |
| `lsp/pini_lsp.lua` | `pini-lsp` 配置表，`vim.lsp.enable('pini_lsp')` 启用 |
| `queries/pini/` | Neovim 查询：highlights、folds、indents、locals |
| `lua/pini/init.lua` | 自动命令、用户命令与索引防重入/超时管理 |
| `lua/pini/semantic.lua` | 语义高亮开关：按缓冲区默认关闭，可显式开启 |
| `lua/pini/watch.lua` | Linux 文件监视兜底：递归监视、事件合并、失败记录与清理 |
| `lua/pini/progress.lua` | `LspProgress` 进度钩子与状态栏文本函数 |
| `lua/pini/health.lua` | `:checkhealth pini` 健康检查 |
| `upstream/` | `nvim-treesitter` 与 `nvim-lspconfig` 收录材料 |
| `scripts/smoke.sh` | 快速冒烟：高亮、插件、索引交互、监视兜底、健康检查与缺 parser 正对照 |
| `scripts/corpus_smoke.sh` | 语料级冒烟：不启动 LSP，遍历 413 个合法文件检查解析树与展示层 |

`queries/pini/` 四类查询已就位：`highlights.scm` 覆盖关键字、类型、函数、字段、字面量、注释与运算符；`folds.scm` 覆盖声明块、函数体、控制流与连续注释；`indents.scm` 给出 `@indent.begin` / `@indent.end` / `@indent.dedent`；`locals.scm` 给出作用域、定义与引用捕获（实验特性）。

## 安装与启用

要求 Neovim 0.13+、`pini-lsp` 可执行文件在 `PATH`（或覆盖 `cmd`），以及 `pini` parser。

1. 把插件仓放进 Neovim 的 `runtimepath`，并启用 LSP 配置：
   ```lua
   vim.opt.runtimepath:append('/path/to/pini.nvim')
   vim.lsp.enable('pini_lsp')
   ```
   包管理器安装后同样执行 `vim.lsp.enable('pini_lsp')`；用户覆盖配置用 `vim.lsp.config('pini_lsp', { ... })` 或 `after/lsp/pini_lsp.lua`，优先级高于 `lsp/`。
2. 准备 `pini-lsp`：在 `pini-bootstrap` 仓构建后，把 `.build/release/bin` 加入 `PATH`（至少有 `pini-lsp` 可执行文件）。也可在 `init.lua` 覆盖：
   ```lua
   vim.lsp.config('pini_lsp', { cmd = { '/path/to/pini-bootstrap/.build/release/bin/pini-lsp' } })
   ```
3. 准备 parser，二选一：
   - 本地构建：在 `tree-sitter-pini` 仓执行 `tree-sitter build --output parser/pini.so`，并把该仓加入 `runtimepath`（Neovim 按 `parser/<lang>.*` 查找）。
   - 从 nvim-treesitter 安装：收录后执行 `:TSInstall pini`。
4. 打开 `.pini` 文件后执行 `:checkhealth pini` 核对环境；完整环境中不应出现 ERROR。

`pini-lsp` 的根目录标记是 `pini.toml`；未放在工作区内的单文件由服务端按独立文件通道处理。

### 安装体检与故障排查

`:checkhealth pini` 依次检查：Neovim 版本（0.13+）、`pini` parser 可加载性与合法样例解析、四类查询加载、`lsp/pini_lsp.lua` 与命令字段、`pini-lsp` 可执行文件、`PiniRebuildIndex`/`PiniSemanticTokens` 命令、语义高亮开关模块、Linux 监视根目录与失败记录、可选 `nvim-treesitter`。

- 缺 parser：按报告提示在 `tree-sitter-pini` 执行 `tree-sitter build --output parser/pini.so` 并把该仓加入 `runtimepath`，或收录后 `:TSInstall pini`。
- 缺查询：确认 `pini.nvim` 在 `runtimepath` 中且 `queries/pini/*.scm` 未被屏蔽。
- 缺 `pini-lsp`：从 `pini-bootstrap` 构建并把 `.build/release/bin` 加入 `PATH`，或用 `vim.lsp.config('pini_lsp', { cmd = { ... } })` 指向绝对路径。

### 语义高亮开关

tree-sitter 高亮是主线，`pini_lsp` 附着缓冲区时默认关闭内置语义记号，避免打开与每次编辑发出全量语义高亮请求。需要时可对当前缓冲区开关：

```vim
:PiniSemanticTokens on
:PiniSemanticTokens off
:PiniSemanticTokens toggle
```

开关偏好记在缓冲区变量 `pini_semantic_tokens`；Lua 侧可用 `require('pini').semantic_tokens().enable(bufnr)` / `disable(bufnr)` / `toggle(bufnr)` / `is_enabled(bufnr)`。开关走 Neovim 0.13 的按缓冲区能力过滤，不保留旧版能力表切换分支。

### 显式索引交互

服务端缺省不在打开、编辑或空闲时自动重建语义快照，需要语义结果时对当前缓冲区执行：

```vim
:PiniRebuildIndex
```

命令向已附着的 `pini_lsp` 客户端发送 `workspace/executeCommand` 的 `pini.rebuildIndex`，完成后提示单元数、符号数与耗时。请求在途期间重复触发只提示「索引正在执行中，忽略重复请求」，不并发堆积；超时或服务端报错会给出可读提示并清除在途状态。超时时间可在 `init.lua` 配置（缺省 600000 ms，覆盖分钟级全量索引）：

```lua
require('pini').setup({ rebuild_timeout_ms = 600000 })
```

重建走进程内后台任务：主循环在索引期间继续读输入，打开、编辑与只读语义请求不排队等待；打开与编辑只标脏并推语法诊断，语义请求在快照未就绪时快速降级，脏期间只读语义读上一份快照，补全在未就绪时回退文档记号与关键字。`$/progress` 经 workDoneProgress 创建与 begin/report/end 上报，进度钩子把状态整理成状态栏文本：`require('pini').progress().statusline()` 或 `require('pini').progress_status()`，无进度时返回空串，无需第三方状态栏依赖。`$/cancelRequest` 命中在途索引命令编号时在检查点取消任务并保留旧快照；索引期间输入代次变化时过期结果被舍弃、保留脏标记，开启 `autoIndex` 时会再排一轮。

### Linux 文件监视兜底

Neovim 0.13 的内置客户端只在 macOS 与 Windows 声明 `workspace.didChangeWatchedFiles` 动态登记；Linux 上 `pini_lsp` 附着缓冲区时由本插件自动按客户端根目录启动递归监视，监视 `.pini` 与 `pini.toml`（跳过 `.git`、`.hg`、`.svn`、`.build`、`.cache`、`node_modules`、`dist`），事件经 100ms 合并后只向根目录匹配的 `pini_lsp` 客户端补发 `workspace/didChangeWatchedFiles`。新建子目录内的 `.pini` 文件、删除目录与其中的已知文件、停止/退出时的句柄清理均已覆盖；监视启动失败（目录不存在、句柄耗尽等）记录告警到 `:checkhealth pini` 与 `require('pini').watch().errors()`，不抛错并保留手动 `:PiniRebuildIndex` 降级路径。其他平台不启动这层监视。

### 服务端配置

`pini-lsp` 接受 `pini` 配置节下的布尔开关 `autoIndex`（缺省 `false`：打开与编辑只标脏并推语法诊断，不自动跑全量索引，可经 `workspace/executeCommand` 的 `pini.rebuildIndex` 显式触发）、`profile`（缺省 `true`：记录刷新各阶段耗时并在重建命令回执里返回）、`cache`（缺省 `true`：索引完成时把工作区索引写入磁盘缓存，二次启动在重建前先服务工作区符号、定义与引用）与 `cacheDir`（缺省空：落工作区 `.build/lsp-cache/`；相对路径按工作区根拼接，绝对路径直用）。缓存目录按格式号与编译器源码摘要分版本，损坏或截断的清单与残留临时文件会被弃用并在下次索引重建覆盖。

### 适配说明

- 默认配置：`autoIndex = false`、`profile = true`、`cache = true`、`cacheDir = ''`。需要语义结果时执行 `:PiniRebuildIndex`；打开与编辑只标脏并推语法诊断，不会自动跑全量索引。
- 进度与取消：`pini-lsp` 的 `$/progress` 已落地，`require('pini').progress_status()` 可直接放进状态栏；`$/cancelRequest` 命中在途 `pini.rebuildIndex` 时在检查点取消并保留上一份快照。
- 磁盘缓存：二次启动在重建前由 `.build/lsp-cache/` 提供工作区符号、定义与引用（`workspace/symbol`、`textDocument/definition`、`textDocument/references`），与整工作区快照结果逐字一致；悬停、补全与类型语义仍需整工作区快照或缓存完成后显式重建。缓存损坏、截断或残留临时文件会弃用并在下次重建覆盖，`pini.cache = false` 可整体关闭。
- 降级行为：快照未就绪时语义请求快速返回空结果，补全回退文档记号与关键字；拉取式诊断在未就绪或脏期间只回语法结果并更新结果编号；语法层能力（文档符号、折叠、选区、文档链接、语义记号、格式化）与语法诊断不依赖快照。
- 上游配置副本：改动 `lsp/pini_lsp.lua` 的默认设置时须同步 `upstream/nvim-lspconfig/pini_lsp.lua`，本地 `scripts/smoke.sh` 与 CI 都做逐字比对。

### 可选增强

补全与模糊查找可使用任意 Neovim LSP 客户端插件（例如 blink.cmp），本插件不依赖也不内置它们；`indents.scm` 与 `locals.scm` 需要 `nvim-treesitter` main 提供的缩进入口，未安装时高亮与折叠仍由核心 API 工作。

## 验证

```bash
bash scripts/smoke.sh          # 快速冒烟：需 Neovim 与 tree-sitter CLI，构建 parser 后跑高亮、插件、索引、监视、健康检查与正对照
bash scripts/corpus_smoke.sh   # 语料级冒烟：需 pini-bootstrap 与 pini-swift 语料目录，可用环境变量指定路径
```

- 快速冒烟：`lsp/pini_lsp.lua` 与 `upstream/nvim-lspconfig/pini_lsp.lua` 逐字一致；高亮捕获与四类查询；语义高亮默认关闭与按缓冲区开关、文件监视事件送达；索引成功回执、防重入、超时与失败；监视自动启动、子目录、排除目录、多根路由、停止清理与失败降级；`checkhealth pini` 完整环境通过（含 `cache`/`cacheDir` 配置提示）与缺失环境修复提示；缺 parser 正对照必须失败。
- 语料级冒烟：不启动 `pini-lsp`，遍历 13 例 legal/pass 用例源文件、70 个 `pini-swift/examples` 顶层示例与自举仓源文件共 413 个合法文件，逐个检查文件类型、高亮器挂载、无 ERROR/MISSING，并在代表文件核对折叠层级与高亮捕获；内置坏语法正对照必须报 ERROR；本地耗时约 2 秒，脚本预算 120 秒（`PINI_SMOKE_MAX_SECONDS` 可调）。语料目录用 `PINI_BOOTSTRAP_DIR`、`PINI_SWIFT_DIR` 指定，语法仓用 `PINI_GRAMMAR_DIR` 指定。

CI（`.github/workflows/ci.yml`）在 Ubuntu 上以最新环境 Neovim 0.13.0 与 tree-sitter-cli 0.27.3 跑上述两套脚本，并覆盖 Linux 自动监视路径；另有可选的 `nvim-treesitter` 缩进接线作业（失败不阻塞主作业）。上游收录材料与维护边界见 `upstream/README.md`。
