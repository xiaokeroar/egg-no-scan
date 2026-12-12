#!/usr/bin/env bash
# 分析 run-fever-debug.sh 产出的 trace。
# 用法: bash analyze-trace.sh [trace/wine-XXXX.log]

set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
LOG="${1:-$(ls -t "$HERE"/trace/wine-*.log 2>/dev/null | head -1)}"

if [ -z "${LOG:-}" ] || [ ! -f "$LOG" ]; then
  echo "找不到 trace 日志。先跑 run-fever-debug.sh"
  exit 1
fi

echo "===== 日志：$LOG ($(du -h "$LOG" | cut -f1))"
echo
echo "----- 各通道条数（top 15）"
grep -aoE '(err|warn|fixme):[a-zA-Z0-9_]+:[A-Za-z0-9_]+' "$LOG" \
  | sed -E 's/:[A-Za-z0-9_]+$//' | sort | uniq -c | sort -rn | head -15

echo
echo "----- crypto / 凭据相关失败（关键字过滤）"
grep -aiE 'crypt|rsaenh|bcrypt|dpapi|cred|schan|secur32|wintrust' "$LOG" \
  | grep -aiE 'fail|error|not (found|supported|implemented)|invalid|denied|unsupported|stub|no such' \
  | sed -E 's/0x[0-9a-fA-F]+/0xX/g' | sort | uniq -c | sort -rn | head -40

echo
echo "----- mpay / Netease / 凭据库路径相关"
grep -aiE 'mpay|netease|unisdk|ldingbay' "$LOG" \
  | grep -aiE 'fail|error|denied|not found|invalid|share|lock' \
  | sed -E 's/0x[0-9a-fA-F]+/0xX/g' | sort | uniq -c | sort -rn | head -30

echo
echo "----- 登录前后凭据库快照对比"
mapfile -t SNAPS < <(ls -d "$HERE"/trace/snapshot-before-* 2>/dev/null | sort)
if [ "${#SNAPS[@]}" -ge 2 ]; then
  echo "（两个快照之间做 sha256 对比，看哪几个库/日志变了）"
  A="${SNAPS[0]}"; B="${SNAPS[-1]}"
  ( cd "$A" && find . -type f -print0 | xargs -0 -r sha256sum ) | sort -k2 > /tmp/_a.sha
  ( cd "$B" && find . -type f -print0 | xargs -0 -r sha256sum ) | sort -k2 > /tmp/_b.sha
  diff -u /tmp/_a.sha /tmp/_b.sha | grep -E '^[-+][0-9a-f]' | sed -E 's/^([-+])[0-9a-f]{64}/\1/' | head -30
else
  echo "只有一个快照（${#SNAPS[@]} 个），再跑一次 run-fever-debug.sh 才有对比。"
fi
