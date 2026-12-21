# 上游收录材料

本目录为 `pini.nvim` 与语法仓 `tree-sitter-pini` 准备提交 `nvim-treesitter` 与 `nvim-lspconfig` 的材料；插件仓运行时配置是单一维护源，CI 会比对 `lsp/pini_lsp.lua` 与本目录副本。

## 文件与用途

| 路径 | 用途 |
| --- | --- |
| `nvim-treesitter-parser.lua` | 追加到 `nvim-treesitter` 的 `lua/nvim-treesitter/parsers.lua` |
| `nvim-lspconfig/pini_lsp.lua` | 直接放入 `nvim-lspconfig/lsp/pini_lsp.lua`，与插件 `lsp/pini_lsp.lua` 逐字一致 |
| `README.md` | 提交前自查、文档条目与查询维护边界 |

`nvim-lspconfig` 的 `doc/configs.md` 由 `---@brief` 注释自动生成，文档入口取本文件「文档条目」段即可。

## 提交前自查

- 语法仓 `tree-sitter-pini` 已具备：GitHub 托管；`src/parser.c` 支持最新 ABI 且与 `grammar.js` 同提交；`src/scanner.c` 为 C99 外部扫描器；reference 查询 `queries/highlights.scm` 可加载；`tree-sitter generate`、`tree-sitter test` 与 413 个合法语料门禁通过。
- 语法仓提交 PR 前按 `nvim-treesitter` 准入要求补齐：上游可复用工作流作业（`tree-sitter/parser-test-action`、`tree-sitter/parse-action`、`tree-sitter/fuzz-action`）与 `ts_query_ls check -f queries/` 查询校验。
- 插件仓 `pini.nvim`：`scripts/smoke.sh` 与 `scripts/corpus_smoke.sh` 在最新环境 Neovim 0.13.0 的 CI 全部通过；`scripts/smoke.sh` 内置缺 parser 正对照、`tests/corpus_smoke.lua` 内置坏语法正对照并按预期失败；`lsp/pini_lsp.lua` 与 `upstream/nvim-lspconfig/pini_lsp.lua` 的 `diff -u` 为空。
- 命令与配置契约定版：配置键 `pini.autoIndex`（缺省 `false`）与 `pini.profile`（缺省 `true`）；命令 `pini.rebuildIndex` 回执含 `units`、`symbols`、`elapsedMs`、`profile`；语义高亮在 `pini_lsp` 附着时默认关闭。
- 准入条件：`nvim-lspconfig` 要求服务器仓库至少 100 stars 或有活跃用户证据；未达标前材料保持就绪，不提交 PR。

## 文档条目

`pini_lsp` 为 Pini 语言服务器，随 `pini-bootstrap` 提供（构建后把 `.build/release/bin` 加入 `PATH`）。根目录从文件向上优先找带 `[workspace]` 的 `pini.toml`，找不到工作区时退回最近含 `pini.toml` 的包根。服务端缺省 `autoIndex = false`：打开、编辑只推语法诊断，语义索引经 `workspace/executeCommand` 的 `pini.rebuildIndex` 显式触发；`profile = true` 时回执携带刷新各阶段耗时。

## 查询维护边界

- 插件仓 `pini.nvim/queries/pini/` 是 Neovim 查询的维护源：`highlights.scm`、`folds.scm`、`indents.scm`、`locals.scm`。
- `nvim-treesitter` 的 `runtime/queries/pini/` 由上游按其 capture 规范维护；首次提交可直接取插件查询并按 `make formatquery`、`make lintquery`、`make checkquery` 校验。插件查询改动时，同一轮向上游提同步 PR，不反向从上游复制。
- 语法仓 `tree-sitter-pini/queries/highlights.scm` 仅作 reference 查询与收录审查用，不进入 Neovim 运行时查询路径。

## 提交流程

1. `nvim-treesitter`：向 `lua/nvim-treesitter/parsers.lua` 加入 `nvim-treesitter-parser.lua` 片段；在 `plugin/filetypes.lua` 无需登记（parser 名与 filetype 同为 `pini`）；提交 `runtime/queries/pini/` 四个查询文件；运行 `make docs` 更新语言列表；本地执行 `:TSInstall pini`、`/scripts/check-parsers.lua pini` 与 `make query`。
2. `nvim-lspconfig`：把 `nvim-lspconfig/pini_lsp.lua` 复制为 `lsp/pini_lsp.lua`；运行 `scripts/docgen.lua` 检查生成的 `configs.md` 条目；确认服务器仓库满足准入条件后提交。

## 收录后的验证

- 干净环境仅装 `nvim-treesitter` 与 `pini.nvim`（或只装上游查询）时，`:TSInstall pini` 后 `.pini` 文件高亮、折叠可用；打开文件不发出语义高亮全量请求。
- `:checkhealth pini` 在 parser、查询、`pini-lsp` 就绪时无 ERROR；`lsp/pini_lsp.lua` 与插件配置逐字一致。
