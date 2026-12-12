# 蛋仔免扫码 · Wine 下网易发烧游戏「记住帐号」失效修复

> 最后更新：2026-12-11
> 项目位置：`/home/xkh2029/文档/deepseek-harness/default-workspace/蛋仔免扫码/`
> 远程仓库：`https://github.com/xiaokeroar/egg-no-scan`（私有）
> 文档位置：`_docx\蛋仔免扫码\`（Windows 侧同一份在 `C:\Users\<WINUSER>\Documents\deepseek-harness\_docx\蛋仔免扫码\`）
> 状态：**已解决**（2026-12-11 修复，用户确认可免扫码）

---

## 1. 这是什么

一句话：**定位并修复「Wine 里跑网易发烧游戏 → 蛋仔派对，每次启动都要手机扫码」的问题。**

现象（用户原话）：手机扫码并勾选「记住帐号，下次登录免扫码」→ 关游戏 → 再启动 →
启动器先弹「你的账号在另一台设备正在运行该游戏」→ 点「进入游戏」→ 游戏登录页又要扫码。

结论：不是没保存凭证，是**启动器缓存的设备号被写成了小写**，服务端按字符串比对，
把同一台机器当成另一台设备，于是「已记住的渠道服账号」永远查不到 → 每次重新出二维码。

| 能力 | 说明 |
| --- | --- |
| 诊断 | 从启动器 / 游戏 / mpay / 注册表 / CEF 缓存 / wine 调试日志里还原整条登录链路 |
| 对照采集 | 一套 Windows 采集脚本（日志 + 凭据库 + 注册表 + db 指纹），用于和 Wine 逐字段比对 |
| 修复 | 把注册表里的设备号 `guid` 改成与 Windows 一致（可一键回滚） |
| 验证 | 三条日志判据，30 秒内确认是否真的免扫码 |

---

## 2. 结论（根因）

同一台机器（双系统）、同一个账号、同一个启动器版本 `w1.18.47.6`，Windows 能免扫码、Wine 不能。
把两边请求头逐字段比对，**唯一不同的身份字段是 `deviceid` 的字母大小写**：

| 字段 | Windows（正常） | Wine（有问题） |
| --- | --- | --- |
| 请求头 `deviceid` | `F4:6B:8C:XX:XX:XX` | `f4:6b:8c:xx:xx:xx` |
| 请求头 `uni-mac` | `<UDID>` | 完全相同 |
| `cv` / `cpu` / `locale` / `memorysize` | `w1.18.47.6` / 同 / `zh_Hans` / `8` | 完全相同 |
| `HKLM\Software\FeverGamesGuid\setting\guid` | `F4:6B:8C:XX:XX:XX` | `f4:6b:8c:xx:xx:xx` |
| `HKCU\Software\FeverGamesFingerprint\unisdk\device` | `amaw…-d` | `amaw…-d`（值不同） |

> 注：`unisdk\device` 由启动器自己维护——改完启动一次就被写回原值（2026-12-11 21:53:31 又变回
> `amawxxxxxxxxxx-d`），因此**真正起作用的是 `guid`**。下表保留那一行，是为了记住「设备身份一共差两处」这个事实。

平台侧「记住帐号」的数据是**按设备**存的，设备标识就是这个 `deviceid` 字符串。两边日志对照：

```text
【Windows，免扫码】
21:39:21  GET /app/v1/third_party_account?app_id=131
          -> {"data":{"account_id":"<ACCOUNT_ID>","account_name":"华为手游账号",
                      "login_channel":"huawei","login_type":-1}}
21:39:24  GET /app/v1/third_party_account/ticket?code=&app_id=131
              &account_id=<ACCOUNT_ID>&device_id=amawxxxxxxxxxx-d
          -> {"ticket":"h9cwv4..."}          ← code 为空，用记住的账号直接换票

【Wine，每次扫码】
21:17:27  GET /app/v1/third_party_account?app_id=131
          -> {"code":200}                     ← 空：服务端不认这台「设备」
          GET /app/v1/third_party_account/ticket?code=86xzyoujwe&...   ← 只能靠刚扫的 code
```

同一个字符串还解释了那个「另一台设备在运行」的假弹窗：游戏上报的是大写
（`playing_apps.device_ids = ["F4:6B:8C:XX:XX:XX"]`），启动器自己发的是小写，跨设备检查按字符串比 →
永远认为别处在玩。修复后两个症状一起消失。

---

## 3. 修复方法

### 3.1 一键脚本（推荐）

```bash
# 先完全退出「网易发烧游戏」和游戏本体（client.exe），否则 wineserver 退出时会把内存里的注册表写回
# TARGET_GUID 取你在 Windows 上的值：reg query "HKLM\Software\FeverGamesGuid\setting" /v guid
TARGET_GUID=F4:6B:8C:AA:BB:CC python3 fix/apply-deviceid.py
python3 fix/apply-deviceid.py --revert   # 回滚
```

脚本做的事：

1. 备份 `~/.wine/system.reg`、`user.reg` 为 `*.bak-deviceid`（只保留最早一份）；
2. 把 `guid` 改成 `F4:6B:8C:XX:XX:XX`；
3. （可选，加 `--with-unisdk`）把 `unisdk\device` 改成 `@ByteArray(<B64>)`；
   实测启动器启动时会把它写回自己的值，**属于无效项**，保留只是为了对齐排查记录。

### 3.2 手动等价（用 wine 命令）

```bash
export WINEPREFIX="$HOME/.wine"
wine reg add 'HKLM\Software\FeverGamesGuid\setting' /v guid /t REG_SZ /d 'F4:6B:8C:XX:XX:XX' /f
# 可选：启动器启动时会把它重算写回，实测对免扫码没有影响
# wine reg add 'HKCU\Software\FeverGamesFingerprint\unisdk' /v device /t REG_SZ \
#      /d '@ByteArray(<B64>)' /f
wine reg query 'HKLM\Software\FeverGamesGuid\setting' /v guid
```

> `@ByteArray(...)` 是 Qt `QSettings` 存 `QByteArray` 的写法（值类型仍是 `REG_SZ`），不是二进制值。

### 3.3 生效与验证

重启启动器后看
`~/.wine/drive_c/users/xkh2029/AppData/Local/FeverGames/FeverGamesInstaller/logs/FeverGamesInstallerLog.txt`，
三条判据全中即为成功：

```text
1) headers: {"deviceid":"F4:6B:8C:XX:XX:XX", ...}                       ← 大写
2) request: .../app/v1/third_party_account?app_id=131, response:
   {"data": {"account_id": "<ACCOUNT_ID>", ...}}                     ← 有账号
3) request .../third_party_account/ticket?code=&...&account_id=<ACCOUNT_ID>
                                                                        ← code 为空
```

修复后实际日志（2026-12-11 21:53）：

```text
21:53:31  headers: {"deviceid":"F4:6B:8C:XX:XX:XX", ...}
21:53:31  GET /app/v1/third_party_account?app_id=131
          -> {"data":{"account_id":"<ACCOUNT_ID>","account_name":"华为手游账号", ...}}
21:53:34  GET /third_party_account/ticket?code=&app_id=131
              &account_id=<ACCOUNT_ID>&device_id=amawxxxxxxxxxx-d
          -> {"ticket":"rlz5ag2tva", ...}      ← 没扫码，直接换到票
```

注意换票时 `device_id` 仍是 Wine 原来的 `amawxxxxxxxxxx-d`，照样成功——再次说明服务端只认 `deviceid` 头。

---

## 4. 诊断工具（下次复发时怎么查）

### 4.1 Linux 侧（Wine）

| 文件 | 作用 |
| --- | --- |
| `run-fever-debug.sh` | 带 `WINEDEBUG=err+warn+crypt+crypt32+rsaenh+bcrypt+secur32+wintrust` 启动启动器，并把 mpay 凭据库做登录前后快照；`FULL_TRACE=1` 追加 `+file+reg` |
| `analyze-trace.sh` | 统计 trace 里的错误通道、crypto/凭据相关失败、两次快照的 sha256 差异 |

### 4.2 Windows 侧（对照组）

| 文件 | 作用 |
| --- | --- |
| `windows/collect.cmd` | 双击运行，按提示选阶段 1/2/3 |
| `windows/collect.ps1` | 采集启动器日志、`Netease\Mpay`、`unisdk`、`HKCU\Software\FeverGames*`、每个 db 的大小/时间/头 16 字节，压成桌面 zip |
| `windows/采集说明.txt` | 六步流程 + 隐私提醒 |

三个阶段：**1 登录前 / 2 刚扫码进游戏后 / 3 重启验证后**。对照点就是第 2 节那张表和那段日志。

---

## 5. 环境事实（都是踩过的坑）

| 项 | 值 |
| --- | --- |
| Wine | `wine-11.23 (Staging)`，前缀 `/home/xkh2029/.wine`（C: → `drive_c`） |
| 游戏本体 | `C:\party_pc`（`bin\client.exe`），用户数据在 `C:\party_pc\Documents\`（便携模式，不写 `%USERPROFILE%\Documents`） |
| 平台 | `C:\Program Files\FeverGames\1.18.47.6`，启动器 `FeverGamesLauncher.exe`，实际干活的是 `FeverGamesInstaller.exe` |
| 启动器日志 | `AppData\Local\FeverGames\FeverGamesInstaller\logs\FeverGamesInstallerLog.txt` |
| 平台凭证 | `HKCU\Software\FeverGames\FeverGamesInstaller\data` → `sdkuid` + `token`（JSON，每次登录刷新） |
| 设备号 | `HKLM\Software\FeverGamesGuid\setting` → `guid`（请求头 `deviceid`）、`udid`（请求头 `uni-mac`） |
| unisdk 设备 | `HKCU\Software\FeverGamesFingerprint\unisdk\device`（`@ByteArray`），用于 mpay 的 `device_id`；**每次启动会被启动器重算写回，改它无效** |
| mpay 凭据库 | 启动器侧 `AppData\Local\FeverGames\FeverGamesInstaller\unisdk\aecglf…-a50-64-mpay.db`；游戏侧 `AppData\Roaming\Netease\Mpay\aecf72…-u5-64-mpay.db` |
| mpay 库格式 | SQLCipher 风格：首 8 字节固定 `93cd4b0214aa7a77`，随后 8 字节每次写都变（盐），整库可原地重写；**不要手工改** |
| 其他日志 | `NtUniSdk.log`、`mpay2.log`、`UniSDK/Canary/*.conf` 全部是加密的，读不出明文 |
| 服务 | `FeverGamesService` 在跑，但每 3 秒刷 `open install file error ... game id 131`（`ProgramData\FeverGamesService\games\131` 空目录），与登录无关 |
| H5 状态 | 启动器 CEF 缓存在 `AppData\Local\FeverGames\FeverGamesInstaller\cache\CefCache`，`localStorage` 里是 `LOADINGBAY_TOKEN` 等 |

**已排除的假设**（别再走一遍）：

| 假设 | 结论 |
| --- | --- |
| 关游戏/关启动器太粗暴，没来得及保存 | ❌ 21:19:45 是 `game.on_exit()` 正常退出，1 分 44 秒后重开仍要扫码 |
| Wine 的 CryptoAPI / DPAPI / 文件锁静默失败 | ❌ 打开全部相关调试通道，无一条相关 `err` |
| 硬件指纹每次启动都变 | ❌ `uni-mac` 三天恒定 |
| 启动器没记住平台账号 | ❌ 注册表 `data\token` 每次登录刷新，启动即自动登录 |
| 已保存账号过期 | ❌ Wine 侧 `third_party_account` 从 12-08 起一直是空，Windows 侧一直有 |
| 需要改 Wine / 打客户端补丁 | ❌ 客户端只是「没查到账号」，没有任何失败调用可修 |

**参考经验（外部）**：同类工具（`idv-login`）里提到华为/小米/vivo 渠道的 token 过期较快，
需要用「渠道 session」而不是扫码 token 去刷新——本项目的问题不是过期，但排查时踩过这条岔路。

---

## 6. 关键决策及理由

1. **只改注册表，不动二进制**：设备号是启动器首次运行时缓存的（注册表 `guid`），之后只读不写；
   改这一个值即可改变全部请求头，风险最低、可回滚。
2. **`unisdk\device` 试着一并改，但实测无效**：启动器启动时会重算写回；换票接口仍带
   `device_id=amawxxxxxxxxxx-d` 也能成功。说明服务端只比对 `deviceid` 头（即 `guid`）。
3. **先对照 Windows 再动手**：Wine 侧日志证明客户端「连保存请求都没发」，单看 Linux 永远推不出来；
   一份 Windows 同版本日志把范围从「代码/网络/CryptoAPI」缩到「一个字符串的大小写」。
4. **不在运行中改注册表**：wineserver 退出时会把内存注册表写回磁盘，运行中改会被覆盖。

---

## 7. 下一步 / 注意

- **复发先查第 2 节那张表的第一行**：只要 `deviceid` 又变回小写，就是同一问题。
- 启动器升级、重装、或 `~/.wine` 重建后，`guid` 会被重新生成（可能又是小写）→ 重跑
  `fix/apply-deviceid.py` 即可。
- 不要让两个系统（Windows / Wine）同时在线同一个账号：现在它们共用同一个设备号，会被平台当成同一台机器。
- 如果哪天 `third_party_account` 有账号但换票失败，优先核对 `unisdk\device` 是否被改回。
- 平台账号（`<ACCOUNT>`）与游戏账号（华为渠道服 `<GAME_UID>`）是两套凭证：
  前者在注册表、后者在平台侧按设备绑定，排查时不要混。

---

## 8. 文件清单

```text
蛋仔免扫码/
├── README.md                 本文件
├── 诊断.md                    完整诊断过程与证据（含每一轮实测记录）
├── fix/apply-deviceid.py     修复脚本（含 --revert 回滚）
├── run-fever-debug.sh        Linux 侧带 WINEDEBUG 启动 + mpay 库快照
├── analyze-trace.sh          trace 分析
├── trace/                    实测产生的 wine 日志（可删）
├── windows/collect.cmd       Windows 采集入口
├── windows/collect.ps1       采集实现
├── windows/采集说明.txt        六步流程
└── win-collect/              三份 Windows 采集包解压结果（可删）
```
