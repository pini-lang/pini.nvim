#!/usr/bin/env bash
# scripts/smoke.sh — headless Neovim 快速冒烟：构建 parser 后跑高亮、插件、索引、监视与健康检查用例。
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
grammar="${PINI_GRAMMAR_DIR:-$root/../tree-sitter-pini}"

if ! command -v nvim >/dev/null 2>&1; then
    echo "行不通  缺 nvim 可执行" >&2
    exit 1
fi
if ! command -v tree-sitter >/dev/null 2>&1; then
    echo "行不通  缺 tree-sitter CLI" >&2
    exit 1
fi
if [ ! -f "$grammar/grammar.js" ]; then
    echo "行不通  缺语法仓 $grammar；用 PINI_GRAMMAR_DIR 指定" >&2
    exit 1
fi

(cd "$grammar" && tree-sitter build --output parser/pini.so >/dev/null 2>&1) || {
    echo "行不通  parser 构建失败" >&2
    exit 1
}

run_case() {
    local script="$1"
    shift
    env "$@" PINI_GRAMMAR_DIR="$grammar" nvim --headless -u NONE -l "$root/tests/$script" || exit 1
}

# 配置一致性：lsp/ 默认设置与上游 nvim-lspconfig 副本必须逐字一致，漂移先红。
if ! diff -u "$root/lsp/pini_lsp.lua" "$root/upstream/nvim-lspconfig/pini_lsp.lua" >/dev/null; then
    echo "行不通  lsp/pini_lsp.lua 与 upstream/nvim-lspconfig/pini_lsp.lua 不一致" >&2
    exit 1
fi
echo "通过  配置一致性：lsp/pini_lsp.lua 与上游副本逐字一致"

run_case highlight_smoke.lua
run_case plugin_smoke.lua
run_case root_dir_smoke.lua
run_case rebuild_smoke.lua
run_case watch_smoke.lua
PINI_HEALTH_MODE=full nvim --headless -u NONE -l "$root/tests/health_smoke.lua" || exit 1
PINI_HEALTH_MODE=missing nvim --headless -u NONE -l "$root/tests/health_smoke.lua" || exit 1

# 正对照：缺 parser 时语料冒烟必须失败，避免冒烟在解析器缺失时误报通过。
neg_list="$(mktemp)"
trap 'rm -f "$neg_list"' EXIT
printf '%s\n' "$root/tests/fixtures/sample.pini" > "$neg_list"
if PINI_GRAMMAR_DIR="$root/tests/missing-parser" PINI_CORPUS_LIST="$neg_list" \
    nvim --headless -u NONE -l "$root/tests/corpus_smoke.lua" >/dev/null 2>&1; then
    echo "行不通  缺 parser 时语料冒烟未失败" >&2
    exit 1
fi
echo "通过  缺 parser 正对照：语料冒烟按预期失败"
