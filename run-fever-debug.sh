#!/usr/bin/env bash
# 带 Wine 调试通道启动网易发烧游戏，并给 mpay 凭据库做登录前后快照。
#
# 用法：
#   1) 先完全退出游戏和启动器（确认 client.exe / FeverGames 都不在了）
#   2) bash run-fever-debug.sh
#   3) 正常扫码登录，进到大厅后退出游戏，再关启动器
#   4) 把 trace/ 目录里的东西交给 AI（或直接跑 analyze-trace.sh）
#
# 想同时抓文件/注册表访问（日志会大很多，可能几百 MB）：
#   FULL_TRACE=1 bash run-fever-debug.sh

set -uo pipefail

PREFIX="${WINEPREFIX:-$HOME/.wine}"
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$HERE/trace"
STAMP="$(date +%Y%m%d-%H%M%S)"
LOG="$OUT/wine-$STAMP.log"
SNAP="$OUT/snapshot-before-$STAMP"

mkdir -p "$OUT" "$SNAP"

MPAY_DIR="$PREFIX/drive_c/users/xkh2029/AppData/Roaming/Netease/Mpay"
UNISDK_DIR="$PREFIX/drive_c/users/xkh2029/AppData/Local/FeverGames/FeverGamesInstaller/unisdk"

snap() {
  local src="$1" dst="$2"
  [ -d "$src" ] || return 0
  mkdir -p "$dst"
  cp -a "$src/." "$dst/" 2>/dev/null || true
}

echo "[1/3] 快照 mpay 凭据库 -> $SNAP"
snap "$MPAY_DIR"   "$SNAP/mpay"
snap "$UNISDK_DIR" "$SNAP/unisdk"

CH="err+warn+crypt+crypt32+rsaenh+bcrypt+secur32+wintrust"
if [ "${FULL_TRACE:-0}" = "1" ]; then
  CH="$CH+file+reg"
fi

export WINEPREFIX="$PREFIX"
export WINEDEBUG="$CH"

echo "[2/3] WINEDEBUG=$CH"
echo "[3/3] 启动器启动中…… 关掉启动器后本脚本会返回"

wine "C:\\Program Files\\FeverGames\\FeverGamesLauncher.exe" 2>"$LOG"

echo
echo "trace 已保存：$LOG  ($(du -h "$LOG" 2>/dev/null | cut -f1))"
echo "再跑一次本脚本就能对比这次的凭据库快照与下一次的差异。"
