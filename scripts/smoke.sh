#!/usr/bin/env bash
# scripts/smoke.sh — headless Neovim 冒烟：构建 parser 后跑高亮查询与插件功能两套用例。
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
PINI_GRAMMAR_DIR="$grammar" nvim --headless -u NONE -l "$root/tests/highlight_smoke.lua" || exit 1
PINI_GRAMMAR_DIR="$grammar" nvim --headless -u NONE -l "$root/tests/plugin_smoke.lua" || exit 1
