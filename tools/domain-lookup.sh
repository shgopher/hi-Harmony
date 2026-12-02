#!/usr/bin/env bash
# tools/domain-lookup.sh — 一个能力域，三源并查（Codelab 正文 / Sample 仓库 / 章节归属）
# 用法：bash tools/domain-lookup.sh 扫码 [--limit N]
# 依赖：仓库内 cache/official-docs/_index/*.tsv 与 CODELABS_BY_CHAPTER.md（无网络、无索引库也能跑）
set -uo pipefail

KW=${1:?用法: bash tools/domain-lookup.sh <能力域关键词> [--limit N]}
LIMIT=${3:-12}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
IDX="$ROOT/cache/official-docs/_index"

[ -f "$IDX/codelabs.tsv" ] || { echo "缺少 $IDX/codelabs.tsv，先跑 tools/cache_codelabs.py" >&2; exit 1; }

echo "== 能力域：$KW"
echo

echo "[1] Codelab 正文（title / desc / 仓库名命中）"
awk -F'\t' -v kw="$KW" '
  NR>1 && (index($2,kw) || index($6,kw) || index($3,kw)) {
    printf "  %-46s %s\n", $2, $1
  }' "$IDX/codelabs.tsv" | head -"$LIMIT"
echo

# 一次排序，[2] 与 [4] 共用：类目/Kit 命中记 2，组件/关键词记 1；Codelabs 官方仓库只做同分微调
ALL=$(awk -F'\t' -v kw="$KW" '
  NR>1 {
    base = (index($3,kw) ? 2 : 0) + (index($4,kw) ? 2 : 0) + (index($5,kw) ? 1 : 0) + (index($6,kw) ? 1 : 0)
    score = base * 10 + (index($2, "HarmonyOS_Codelabs") ? 1 : 0)
    if (base > 0) printf "%d\t%d\t%-72s 类目=%s\n", base, score, $2, $3
  }' "$IDX/samples_tags.tsv" | sort -t$'\t' -k2,2nr)

STRONG=$(echo "$ALL" | awk -F'\t' '$1 >= 2' | cut -f3-)
WEAK=$(echo "$ALL" | awk -F'\t' '$1 == 1' | cut -f3-)

echo "[2] Sample 仓库（类目 / Kit 命中优先，组件 / 关键词次之）"
if [ -n "$STRONG" ]; then
  echo "$STRONG" | head -"$LIMIT" | sed 's/^/  /'
  FIRST=$(echo "$STRONG" | head -n 1)
else
  echo "  （类目/Kit 无命中，下面是关键词匹配，仅供参考）"
  echo "$WEAK" | head -"$LIMIT" | sed 's/^/  /'
  FIRST=$(echo "$WEAK" | head -n 1)
fi
echo

echo "[3] 章节归属（Codelab→章节 初判，写正文前需复核）"
grep -F "$KW" "$IDX/CODELABS_BY_CHAPTER.md" | grep '^|' | awk -F'|' '{printf "  %-6s %s\n", $2, $3}' | head -"$LIMIT"
echo

echo "[4] 从哪读起（[2] 第一个仓库的 pages/ 文件，按行数排序）"
echo "$FIRST" | awk '{print $1}' |
while read -r repo; do
  [ -n "$repo" ] && [ -d "$ROOT/$repo" ] || continue
  echo "  $repo"
  list=$(find "$ROOT/$repo/entry/src/main/ets/pages" -name '*.ets' 2>/dev/null)
  [ -n "$list" ] || list=$(find "$ROOT/$repo" -name '*.ets' 2>/dev/null)
  echo "$list" | xargs wc -l 2>/dev/null | sort -rn |
    grep -v ' total$' | head -3 |
    awk -v r="$ROOT/" '{ sub(r, "", $2); printf "    %s 行  %s\n", $1, $2 }'
done
