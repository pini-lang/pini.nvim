# pini.nvim

Pini 语言的 Neovim 插件：`.pini` 文件类型识别、tree-sitter 高亮与折叠、`pini-lsp` 的 LSP 配置、语义高亮开关与 Linux 文件监视兜底。语义能力由 `pini-lsp` 提供，单文件展示能力由 `tree-sitter-pini` 的 parser 与查询提供。

## 目录

| 路径 | 内容 |
| --- | --- |
| `ftdetect/pini.lua` | 把 `.pini` 注册为 `pini` 文件类型 |
| `ftplugin/pini.lua` | 启用 tree-sitter 高亮与折叠，缩进复用 nvim-treesitter |
| `plugin/pini.lua` | 插件加载入口，调用 `require('pini').setup()` |
| `lsp/pini_lsp.lua` | `pini-lsp` 配置表，`vim.lsp.enable('pini_lsp')` 启用 |
| `queries/pini/` | Neovim 查询：highlights、folds、indents、locals |
| `lua/pini/init.lua` | 自动命令装配与 `:PiniSemanticTokens` 用户命令 |
| `lua/pini/semantic.lua` | 语义高亮开关：按缓冲区默认关闭，可显式开启 |
| `lua/pini/watch.lua` | Linux 文件监视兜底：按工作区监视并补发 `workspace/didChangeWatchedFiles` |

`queries/pini/` 四类查询已就位：`highlights.scm` 覆盖关键字、类型、函数、字段、字面量、注释与运算符；`folds.scm` 覆盖声明块、函数体、控制流与连续注释；`indents.scm` 给出 `@indent.begin` / `@indent.end` / `@indent.dedent`；`locals.scm` 给出作用域、定义与引用捕获（实验特性）。

## 使用

要求 Neovim 0.12+、`pini-lsp` 可执行文件在 `PATH`（或覆盖 `cmd`），以及 `pini` parser。

1. 把插件仓放进 Neovim 的 `runtimepath`，本地开发可加：
   ```lua
   vim.opt.runtimepath:append('/path/to/pini.nvim')
   vim.lsp.enable('pini_lsp')
   ```
2. 准备 parser，二选一：
   - 本地构建：在 `tree-sitter-pini` 仓执行 `tree-sitter build --output parser/pini.so`，并把该仓加入 `runtimepath`（Neovim 按 `parser/<lang>.*` 查找）。
   - 从 nvim-treesitter 安装：收录后执行 `:TSInstall pini`。

`pini-lsp` 的根目录标记是 `pini.toml`；未放在工作区内的单文件由服务端按独立文件通道处理。

### 语义高亮开关

tree-sitter 高亮是主线，`pini_lsp` 附着缓冲区时默认关闭内置语义记号，避免打开与每次编辑发出全量语义高亮请求。需要时可对当前缓冲区开关：

```vim
:PiniSemanticTokens on
:PiniSemanticTokens off
:PiniSemanticTokens toggle
```

开关偏好记在缓冲区变量 `pini_semantic_tokens`；Lua 侧可用 `require('pini').semantic_tokens().enable(bufnr)` / `disable(bufnr)` / `toggle(bufnr)` / `is_enabled(bufnr)`。

### 显式重建索引

服务端缺省不在打开、编辑或空闲时自动重建语义快照，需要语义结果时对当前缓冲区执行：

```vim
:PiniRebuildIndex
```

命令向已附着的 `pini_lsp` 客户端发送 `workspace/executeCommand` 的 `pini.rebuildIndex`，完成后提示单元数、符号数与耗时。重建期间服务端仍为单线程同步执行；打开与编辑只标脏并推语法诊断，语义请求在快照未就绪期间快速降级为空结果。

### Linux 文件监视兜底

Neovim 0.12+ 的内置客户端只在 macOS 与 Windows 声明 `workspace.didChangeWatchedFiles` 动态登记；Linux 上由本插件按客户端根目录递归监视 `.pini` 与 `pini.toml`（跳过 `.git`、`.build`、`node_modules` 等目录），事件经 100ms 合并后向绑定的 `pini_lsp` 客户端补发 `workspace/didChangeWatchedFiles`。其他平台不启动这层监视。

### 服务端配置

`pini-lsp` 接受 `pini` 配置节下的布尔开关 `autoIndex`（缺省 `false`：打开与编辑只标脏并推语法诊断，不自动跑全量索引，可经 `workspace/executeCommand` 的 `pini.rebuildIndex` 显式触发）与 `profile`（缺省 `true`：记录刷新各阶段耗时并在重建命令回执里返回）。

## 验证

```bash
bash scripts/smoke.sh   # 需 Neovim 与 tree-sitter CLI，构建 parser 后跑高亮捕获与插件功能两套用例
```

两套用例：高亮冒烟核对关键字、类型、注释、文档注释、插值与四类查询；插件冒烟用假 LSP 服务核对语义高亮默认关闭与按缓冲区开关、Linux 文件监视兜底对新建/修改/删除与清单文件事件的合并送达。
