# pini.nvim

Pini 语言的 Neovim 插件：`.pini` 文件类型识别、tree-sitter 高亮与折叠、`pini-lsp` 的 LSP 配置。语义能力由 `pini-lsp` 提供，单文件展示能力由 `tree-sitter-pini` 的 parser 与查询提供。

## 目录

| 路径 | 内容 |
| --- | --- |
| `ftdetect/pini.lua` | 把 `.pini` 注册为 `pini` 文件类型 |
| `ftplugin/pini.lua` | 启用 tree-sitter 高亮与折叠，缩进复用 nvim-treesitter |
| `lsp/pini_lsp.lua` | `pini-lsp` 配置表，`vim.lsp.enable('pini_lsp')` 启用 |
| `queries/pini/` | Neovim 查询：highlights、folds、indents、locals |
| `lua/pini/` | Linux 文件监视兜底与语义高亮开关的模块入口（待接入） |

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

## 验证

```bash
bash scripts/smoke.sh   # 需 Neovim 与 tree-sitter CLI，构建 parser 后核对四类查询与四类高亮捕获
```
