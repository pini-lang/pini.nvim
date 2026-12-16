# pini.nvim

Pini 语言的 Neovim 插件：`.pini` 文件类型识别、tree-sitter 高亮与折叠、`pini-lsp` 的 LSP 配置。语义能力由 `pini-lsp` 提供，单文件展示能力由 `tree-sitter-pini` 的 parser 与查询提供。

当前为骨架：文件类型识别、tree-sitter 启动与 LSP 配置已就位；`queries/pini/` 只有注释节点捕获，Linux 文件监视兜底与语义高亮开关待接入 `lua/pini/`。

## 目录

| 路径 | 内容 |
| --- | --- |
| `ftdetect/pini.lua` | 把 `.pini` 注册为 `pini` 文件类型 |
| `ftplugin/pini.lua` | 启用 tree-sitter 高亮与折叠，缩进复用 nvim-treesitter |
| `lsp/pini_lsp.lua` | `pini-lsp` 配置表，`vim.lsp.enable('pini_lsp')` 启用 |
| `queries/pini/` | Neovim 查询：highlights、folds、indents、locals |
| `lua/pini/` | Linux 文件监视兜底与语义高亮开关的模块入口 |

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
