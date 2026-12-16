#!/usr/bin/env bash
# scripts/corpus_smoke.sh — 语料级 headless Neovim 冒烟：不启动 pini-lsp，遍历合法语料检查展示层。
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
grammar="${PINI_GRAMMAR_DIR:-$root/../tree-sitter-pini}"
bootstrap="${PINI_BOOTSTRAP_DIR:-$root/../pini-bootstrap}"
swift="${PINI_SWIFT_DIR:-$root/../pini-swift}"

for tool in nvim tree-sitter; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "行不通  缺 $tool 可执行" >&2
        exit 1
    fi
done
if [ ! -f "$grammar/grammar.js" ]; then
    echo "行不通  缺语法仓 $grammar；用 PINI_GRAMMAR_DIR 指定" >&2
    exit 1
fi
for dir in "$bootstrap" "$swift"; do
    if [ ! -d "$dir" ]; then
        echo "行不通  缺语料目录 $dir" >&2
        exit 1
    fi
done
if [ ! -d "$bootstrap/packages" ] || [ ! -d "$bootstrap/lsp" ] || [ ! -d "$swift/examples" ]; then
    echo "行不通  语料目录结构不符，检查 PINI_BOOTSTRAP_DIR 与 PINI_SWIFT_DIR" >&2
    exit 1
fi

(cd "$grammar" && tree-sitter build --output parser/pini.so >/dev/null 2>&1) || {
    echo "行不通  parser 构建失败" >&2
    exit 1
}

list="$(mktemp)"
trap 'rm -f "$list"' EXIT
: > "$list"

# 合法语料选取规则与 tree-sitter-pini 的 check-corpus.sh 保持一致。
for toml in "$bootstrap"/tests/conformance/cases/*/case.toml; do
    [ -f "$toml" ] || continue
    if grep -q -E '^category = "legal"' "$toml" && grep -q -E '^kind = "pass"' "$toml"; then
        find "$(dirname "$toml")" -name '*.pini' -type f | sort >> "$list"
    fi
done
find "$swift/examples" -maxdepth 1 -name '*.pini' -type f | sort >> "$list"
find "$bootstrap/packages" "$bootstrap/stdlib" "$bootstrap/lsp" -name '*.pini' -type f | sort >> "$list"

count="$(wc -l < "$list" | tr -d ' ')"
if [ "$count" -lt 1 ]; then
    echo "行不通  合法语料清单为空" >&2
    exit 1
fi

start="$(date +%s)"
PINI_GRAMMAR_DIR="$grammar" PINI_CORPUS_LIST="$list" \
    nvim --headless -u NONE -l "$root/tests/corpus_smoke.lua" || exit 1
elapsed=$(( $(date +%s) - start ))
budget="${PINI_SMOKE_MAX_SECONDS:-120}"
if [ "$elapsed" -gt "$budget" ]; then
    echo "行不通  语料级冒烟耗时 ${elapsed}s 超出预算 ${budget}s" >&2
    exit 1
fi
echo "通过  语料级冒烟覆盖 $count 个合法文件，耗时 ${elapsed}s（预算 ${budget}s）"
