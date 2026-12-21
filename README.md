# pini.nvim

Pini 语言的 Neovim 插件：`.pini` 文件类型识别、tree-sitter 高亮与折叠、`pini-lsp` 的 LSP 配置、语义高亮开关、显式索引交互与 Linux 文件监视兜底。语义能力由 `pini-lsp` 提供，单文件展示能力由 `tree-sitter-pini` 的 parser 与查询提供。

## 目录

| 路径 | 内容 |
| --- | --- |
| `ftdetect/pini.lua` | 把 `.pini` 注册为 `pini` 文件类型 |
| `ftplugin/pini.lua` | 启用 tree-sitter 高亮与折叠、默认展开折叠层，缩进复用 nvim-treesitter；缺 parser 时不抛错 |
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

`queries/pini/` 四类查询已就位：`highlights.scm` 覆盖关键字、类型、函数、字段、字面量、注释与运算符；`folds.scm` 只折叠代码块（函数体与分支、循环、用例等 `block`）与连续注释，不折叠函数、方法、复合类型与声明块，打开时默认展开（`foldlevel = 99`）；`indents.scm` 给出 `@indent.begin` / `@indent.end` / `@indent.dedent`；`locals.scm` 给出作用域、定义与引用捕获（实验特性）。

## 手动安装

以下流程面向不使用插件管理器、从源码或发布包手工组装的场景。需要放到位的东西只有三样：`pini.nvim` 插件、`tree-sitter-pini` 的 parser、`pini-lsp` 可执行文件。

### 前置条件

- Neovim 0.13.0 或更新版本（使用内置 `vim.lsp` 与 `vim.treesitter`）。
- `git` 与 C 编译器（`cc`/`clang`），用于编译 parser。
- `tree-sitter` CLI 0.27.3（仅本地构建 parser 需要，版本须与 `tree-sitter-pini/package.json` 固定版本一致）。
- `pini-lsp`（随 `pini-bootstrap` 发布包分发，或由自举仓源码构建产出）。

### 1. 放置插件与语法仓

选一个目录存放仓库（下文以 `~/src` 为例）：

```bash
mkdir -p ~/src
git clone https://github.com/pini-lang/pini.nvim.git ~/src/pini.nvim
git clone https://github.com/pini-lang/tree-sitter-pini.git ~/src/tree-sitter-pini
```

### 2. 编译 tree-sitter parser

```bash
cd ~/src/tree-sitter-pini
tree-sitter --version   # 须为 0.27.3
tree-sitter build --output parser/pini.so
ls -l parser/pini.so
```

若本机 `tree-sitter` 版本不符，仓库已固定 `tree-sitter-cli` 0.27.3，可改用 `npm install && npx tree-sitter build --output parser/pini.so`。

`parser/pini.so` 是构建产物（已被 `.gitignore` 忽略）。Neovim 按 `parser/pini.*` 在 `runtimepath` 里查找，二选一：

- 方式 A：把 `~/src/tree-sitter-pini` 一起加入 `runtimepath`（第 4 步的配置默认采用此方式）。
- 方式 B：拷到 Neovim 用户运行时目录，之后不必再把语法仓加入 `runtimepath`：
  ```bash
  mkdir -p "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site/parser"
  cp parser/pini.so "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site/parser/pini.so"
  ```

### 3. 准备 pini-lsp

任选其一：

- 发布包：下载 `pini-<三元组>.tar.gz`，解压到前缀目录（例如 `~/.local`），确认 `bin/pini-lsp`、`lib/libPiniRuntime*` 与 `stdlib/` 位于同一前缀下：
  ```bash
  tar -xzf pini-<三元组>.tar.gz -C "$HOME/.local"
  "$HOME/.local/bin/pini-lsp" --version
  ```
- 源码构建：需要 Swift 6.4（只用于编译宿主种子）：
  ```bash
  git clone https://github.com/pini-lang/pini-bootstrap.git ~/src/pini-bootstrap
  cd ~/src/pini-bootstrap
  bash tools/seed.sh                                  # 取回并构建宿主种子
  bash tools/build.sh                                 # 构建自举工作区，产物在 .build/release/
  bash tools/install.sh --prefix "$HOME/.local"       # 安装 pini、pini-lsp、libPiniRuntime 与 stdlib
  "$HOME/.local/bin/pini-lsp" --version
  ```

构建树内的 `.build/release/bin/pini-lsp` 也可直接运行（同级的 `libPiniRuntime` 会被自动找到），但换目录或搬迁后需保留前缀布局，建议经 `tools/install.sh` 安装。

把 `pini-lsp` 所在目录加入 `PATH`：

```bash
export PATH="$HOME/.local/bin:$PATH"
```

也可以不改 `PATH`，在第 4 步用 `cmd` 指向绝对路径。

### 4. 配置 Neovim

在 `~/.config/nvim/init.lua` 中加入：

```lua
-- 插件与语法仓进入 runtimepath（采用第 2 步方式 B 拷贝 parser 时，第二行可省）
vim.opt.runtimepath:append(vim.fn.expand('~/src/pini.nvim'))
vim.opt.runtimepath:append(vim.fn.expand('~/src/tree-sitter-pini'))

-- 若 pini-lsp 不在 PATH，覆盖默认命令（须在 vim.lsp.enable 之前执行）
-- vim.lsp.config('pini_lsp', { cmd = { vim.fn.expand('~/src/pini-bootstrap/.build/release/bin/pini-lsp') } })

-- 启用插件的 lsp/pini_lsp.lua 配置
vim.lsp.enable('pini_lsp')
```

- `plugin/pini.lua` 加载时会自动调用 `require('pini').setup()`，无需手工 setup；需要调整索引超时等选项时再在 `init.lua` 里调用 `require('pini').setup({ rebuild_timeout_ms = 600000 })`。
- 用户覆盖配置用 `vim.lsp.config('pini_lsp', { ... })` 或 `after/lsp/pini_lsp.lua`，优先级高于插件的 `lsp/pini_lsp.lua`。
- `pini-lsp` 的根目录从文件向上最多八层查找：优先带 `[workspace]` 的 `pini.toml` 工作区根，找不到工作区时退回最近含 `pini.toml` 的包根；没有任何清单的独立文件以空根启动，由服务端按单文件通道处理。
- 也可不写前两行 `runtimepath`，改把两个仓库放进 Neovim 原生包目录（启动时自动加载，仍需 `vim.lsp.enable('pini_lsp')`）：
  ```bash
  mkdir -p "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site/pack/pini/start"
  git clone https://github.com/pini-lang/pini.nvim.git "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site/pack/pini/start/pini.nvim"
  git clone https://github.com/pini-lang/tree-sitter-pini.git "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site/pack/pini/start/tree-sitter-pini"
  cd "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site/pack/pini/start/tree-sitter-pini" && tree-sitter build --output parser/pini.so
  ```

### 5. 验证安装

打开一个带 `pini.toml` 的工作区里的 `.pini` 文件（例如 `~/src/pini-bootstrap/lsp/src/api/server.pini`），在 Neovim 中依次核对：

```vim
:set filetype?          " 应为 filetype=pini
:checkhealth pini       " 完整环境不应出现 ERROR
:lua =vim.lsp.get_clients({ bufnr = 0 })[1] ~= nil   " 应为 true，表示 pini_lsp 已附着
:PiniRebuildIndex       " 先提示「索引开始」，完成后提示「索引完成：N 单元 / M 符号 / xx ms」
```

- 高亮与折叠不依赖 `pini-lsp`：即使 `pini-lsp` 未就位，打开 `.pini` 文件仍应有 tree-sitter 高亮与折叠，`:checkhealth pini` 会指明缺哪项及修复命令。
- 悬停、定义、引用、补全、签名、工作区符号与语义诊断需要先完成一次 `:PiniRebuildIndex`；重建前除磁盘缓存可服务的工作区符号/定义/引用外会快速降级。
- 在仓库内可用两套脚本自检（不依赖插件管理器）：
  ```bash
  cd ~/src/pini.nvim
  bash scripts/smoke.sh          # 需 Neovim 与 tree-sitter CLI，同级的 tree-sitter-pini 会用来自建 parser
  bash scripts/corpus_smoke.sh   # 另需 PINI_BOOTSTRAP_DIR、PINI_SWIFT_DIR 指向语料仓
  ```

### 仅在工作区加载（不改全局配置）

不想动全局 `init.lua` 时，用 Neovim 的 `exrc` 把配置限定在工作区目录树内：全局配置只需有 `vim.opt.exrc = true`（一行即可），在工作区根放一个 `.nvim.lua`。Neovim 从该目录或其任意子目录启动时会加载它，从目录树外启动则不加载任何 Pini 配置。

```lua
-- <工作区>/.nvim.lua：只在包含本文件的工作区树内生效
local root = vim.fs.dirname(debug.getinfo(1, 'S').source:gsub('^@', ''))

vim.opt.runtimepath:append(root .. '/pini.nvim')
vim.opt.runtimepath:append(root .. '/tree-sitter-pini')

require('pini').setup()
vim.filetype.add({ extension = { pini = 'pini' } })

vim.lsp.config('pini_lsp', {
  cmd = { root .. '/pini-bootstrap/.build/release/bin/pini-lsp' },
})
vim.lsp.enable('pini_lsp')
```

- 按实际目录布局调整路径：仓库不在工作区根或 `pini-lsp` 装在 `~/.local/bin` 时改对应项；parser 已拷到 `site/parser/` 时可省去 `tree-sitter-pini` 的 `runtimepath` 行。
- 显式执行 `require('pini').setup()` 与 `vim.filetype.add`，避免插件脚本加载顺序受全局插件管理器影响；插件自身加载后重复调用是幂等的。
- `exrc` 只执行 `trust` 列表中的文件：首次打开时 Neovim 提示 `exrc: Found untrusted code`，查看 `.nvim.lua` 后执行 `:trust` 再重启即可（信任按文件内容哈希记录，改动 `.nvim.lua` 后需重新 `:trust`）。也可预先登记：
  ```bash
  nvim --headless -c "lua vim.secure.trust({ action = 'allow', path = '<工作区>/.nvim.lua' })" -c 'qa!'
  ```
- 会话内验证方式与第 5 步相同：`:set filetype?` 应为 `pini`，`:checkhealth pini` 无 ERROR，`:PiniRebuildIndex` 可完成索引。

### 安装体检与故障排查

`:checkhealth pini` 依次检查：Neovim 版本（0.13+）、`pini` parser 可加载性与合法样例解析、四类查询加载、`lsp/pini_lsp.lua` 与命令字段、`pini-lsp` 可执行文件、`PiniRebuildIndex`/`PiniSemanticTokens` 命令、语义高亮开关模块、Linux 监视根目录与失败记录、可选 `nvim-treesitter`。

- 缺 parser 或解析报 ERROR：确认 `tree-sitter` 版本为 0.27.3 后在 `tree-sitter-pini` 重新执行 `tree-sitter build --output parser/pini.so`；确认 `parser/pini.so` 位于 `runtimepath` 中（方式 A 检查语法仓是否加入 `runtimepath`，方式 B 检查 `site/parser/pini.so` 是否拷对）；收录后也可 `:TSInstall pini`。
- 缺查询：确认 `pini.nvim` 在 `runtimepath` 中或位于 `site/pack/*/start/` 下，且 `queries/pini/*.scm` 未被屏蔽。
- 缺 `pini-lsp` 或报不可执行：把安装前缀的 `bin/`（如 `~/.local/bin`）加入 `PATH`，或用 `vim.lsp.config('pini_lsp', { cmd = { ... } })` 指向绝对路径。
- `pini-lsp` 启动即报找不到 `libPiniRuntime`：发布包与 `tools/install.sh` 都要求 `bin/`、`lib/` 与 `stdlib/` 同前缀落位，不要只拷贝可执行文件；重新解压发布包或重跑 `tools/install.sh`。
- 打开 `.pini` 后没有高亮/折叠：先执行 `:set filetype?`，不是 `pini` 说明插件未进入 `runtimepath` 或 `ftdetect/pini.lua` 未加载。
- 文件类型正确但未附着 `pini_lsp`：检查 `init.lua` 中是否执行 `vim.lsp.enable('pini_lsp')`，以及工作区根是否有 `pini.toml`；`cmd` 覆盖须写在 `vim.lsp.enable` 之前。
- Neovim 版本低于 0.13：插件按 0.13 能力实现，需升级 Neovim。

### 维护与卸载

维护：

- 文法或查询更新后：在 `tree-sitter-pini` 重编 parser（`tree-sitter build --output parser/pini.so`；用第 2 步方式 B 时再拷一次到 `site/parser/pini.so`），再重启 Neovim。`pini.nvim` 的查询随仓库更新，无需额外步骤。
- `pini-lsp` 更新后：经源码构建的重跑 `tools/build.sh`（或 `tools/install.sh --prefix ...` 重新安装）；路径不变时配置无须改动，`pini-lsp --version` 可核对。工作区缓存 `.build/lsp-cache/` 按编译器源码摘要分版本，变化后会自动弃用并重建，无需手工清理。
- 工作区 `.nvim.lua` 改动后需重新 `:trust`；工作区目录搬移或改名后需为新路径重新 `:trust`，旧记录可用 `:trust ++remove`（先打开该文件）或 `vim.secure.trust({ action = 'remove', path = '<路径>' })` 清理。只有手写死路径的配置才需要同步改路径（示例用 `debug.getinfo` 取根，无需改）。
- 自检：`:checkhealth pini` 检查完整环境；`bash scripts/smoke.sh` 与 `bash scripts/corpus_smoke.sh` 运行仓库自带冒烟（后者需 `PINI_BOOTSTRAP_DIR`、`PINI_SWIFT_DIR`）。

卸载：

- 仅工作区方式：删除工作区根 `.nvim.lua`，移除其信任记录（`vim.secure.trust({ action = 'remove', path = '<工作区>/.nvim.lua' })`）；不再需要时可删工作区 `.build/lsp-cache/`。全局 `init.lua` 只留 `exrc` 开关，不影响其他工作区；再也不用 `exrc` 时再移除该行。
- 全局手装方式：删 `init.lua` 中的两行 `runtimepath` 与 `vim.lsp.enable('pini_lsp')`（以及可选的 `vim.lsp.config` 覆盖），或删除 `site/pack/pini/start/` 下两个仓库；删除 parser（`tree-sitter-pini/parser/pini.so` 或 `site/parser/pini.so`）；删除 `pini-lsp` 安装前缀中的 `bin/pini-lsp`、`lib/libPiniRuntime*` 与 `stdlib/`（或直接删构建树 `.build/`）；曾把 `~/.local/bin` 加入 `PATH` 的可按个人习惯保留或移除。
- 插件管理器方式：删除对应的插件规格文件并重载 Neovim。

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
