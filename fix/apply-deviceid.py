#!/usr/bin/env python3
"""修复 Wine 下「网易发烧游戏 → 蛋仔派对」每次都要手机扫码。

原理
----
平台按设备保存「记住帐号」的渠道服账号，设备标识就是请求头 `deviceid`，
它来自启动器首次运行时缓存在注册表里的值：

    HKLM\\Software\\FeverGamesGuid\\setting
        guid = <Windows 上是大写，如 F4:6B:8C:AA:BB:CC>   ← 请求头 deviceid
        udid = <uni-mac>                                   ← 两边一致，不用动

Wine 首次运行这个前缀时可能把 `guid` 写成了小写，服务端按字符串比对，
于是把同一台机器当成「另一台设备」：已记住的账号查不到（每次重新扫码），
还会误弹「你的账号在另一台设备正在运行该游戏」。

用法
----
    # 1) 先在能免扫码的 Windows 上取值：
    #    reg query "HKLM\\Software\\FeverGamesGuid\\setting" /v guid
    # 2) 完全退出启动器和游戏后执行：
    TARGET_GUID=F4:6B:8C:AA:BB:CC python3 fix/apply-deviceid.py
    # 3) 想撤销：
    python3 fix/apply-deviceid.py --revert

前提：wineserver 退出时会把内存里的注册表写回磁盘，所以必须先关掉所有 Wine 程序。
"""

import os
import re
import shutil
import sys

PREFIX = os.environ.get("WINEPREFIX", os.path.expanduser("~/.wine"))
SYSTEM_REG = os.path.join(PREFIX, "system.reg")
BACKUP_SUFFIX = ".bak-deviceid"

KEY = r"[Software\\FeverGamesGuid\\setting]"
GUID_RE = re.compile(r'("guid"=")([^"]*)(")')


def section_bounds(text, header):
    start = text.find(header)
    if start < 0:
        return None
    nxt = text.find("\n[", start + len(header))
    return start, (len(text) if nxt < 0 else nxt)


def main():
    if "--revert" in sys.argv:
        src = SYSTEM_REG + BACKUP_SUFFIX
        if not os.path.exists(src):
            sys.exit(f"没有备份：{src}")
        shutil.copy2(src, SYSTEM_REG)
        print(f"已回滚 {SYSTEM_REG}")
        return

    target = os.environ.get("TARGET_GUID", "").strip()
    if not target:
        sys.exit("请设置 TARGET_GUID（Windows 上 HKLM\\Software\\FeverGamesGuid\\setting 的 guid 值）")

    text = open(SYSTEM_REG, encoding="utf-8", errors="surrogateescape").read()
    bounds = section_bounds(text, KEY)
    if not bounds:
        sys.exit(f"没找到注册表段 {KEY}，确认 WINEPREFIX 是否正确")
    lo, hi = bounds
    block = text[lo:hi]

    m = GUID_RE.search(block)
    if not m:
        sys.exit("段里没有 guid 值，未修改")
    old = m.group(2)
    if old == target:
        print(f"guid 已经是 {target}，无需修改")
        return

    if not os.path.exists(SYSTEM_REG + BACKUP_SUFFIX):
        shutil.copy2(SYSTEM_REG, SYSTEM_REG + BACKUP_SUFFIX)
        print(f"已备份 -> {SYSTEM_REG + BACKUP_SUFFIX}")

    new_block = block[:m.start()] + m.group(1) + target + m.group(3) + block[m.end():]
    open(SYSTEM_REG, "w", encoding="utf-8", errors="surrogateescape").write(text[:lo] + new_block + text[hi:])
    print(f"已修改 guid: {old} -> {target}")
    print("现在可以启动「网易发烧游戏」验证；判据见 README 第 3.3 节。")


if __name__ == "__main__":
    main()
