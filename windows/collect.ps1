param([int]$Stage = 0)

# 蛋仔免扫码 · Windows 侧采集脚本
# 收集：启动器日志、mpay 凭据库、UniSDK 状态、注册表、db 指纹

$ErrorActionPreference = 'SilentlyContinue'
$stamp   = Get-Date -Format 'yyyyMMdd-HHmmss'
$desktop = [Environment]::GetFolderPath('Desktop')
$root    = Join-Path $desktop 'EggyLogin-collect'
$dst     = Join-Path $root ("stage{0}-{1}" -f $Stage, $stamp)
New-Item -ItemType Directory -Force -Path $dst | Out-Null

function Copy-Dir($src, $name) {
  if (-not (Test-Path $src)) { return 'missing' }
  $t = Join-Path $dst $name
  New-Item -ItemType Directory -Force -Path $t | Out-Null
  Copy-Item -Path (Join-Path $src '*') -Destination $t -Recurse -Force
  $n = (Get-ChildItem -Path $t -Recurse -File | Measure-Object).Count
  return ("copied {0} files" -f $n)
}

# 1) 启动器日志（FeverGamesInstallerLog.txt 等）
$ok1 = Copy-Dir (Join-Path $env:LOCALAPPDATA 'FeverGames\FeverGamesInstaller\logs') 'launcher-logs'
# 2) 启动器侧 mpay 凭据库 + 游戏侧 mpay 凭据库
$ok2 = Copy-Dir (Join-Path $env:LOCALAPPDATA 'FeverGames\FeverGamesInstaller\unisdk') 'unisdk'
$ok3 = Copy-Dir (Join-Path $env:APPDATA 'Netease\Mpay') 'mpay'
# 3) 注册表（设备号、第三方账号开关、平台 token）
reg.exe export 'HKCU\Software\FeverGames' (Join-Path $dst 'FeverGames.reg') /y | Out-Null
reg.exe export 'HKCU\Software\FeverGamesFingerprint' (Join-Path $dst 'FeverGamesFingerprint.reg') /y | Out-Null

# 4) 环境与进程
$info = @()
$info += "stage=$Stage"
$info += "time=" + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
$info += "host=" + $env:COMPUTERNAME
$info += "user=" + $env:USERNAME
$info += "copy-launcher-logs=$ok1 copy-unisdk=$ok2 copy-mpay=$ok3"
$info += "--- processes ---"
$info += (Get-Process | Where-Object { $_.ProcessName -match 'client|FeverGames|mpay|wineserver' } |
          ForEach-Object { "{0} {1} {2}" -f $_.ProcessName, $_.Id, $_.StartTime })
$info | Set-Content -Path (Join-Path $dst 'info.txt') -Encoding UTF8

# 5) 每个 .db 的大小/时间和头 16 字节（用来看库有没有被重写、salt 有没有变）
$lines = @()
$lines += "name`tsize`tlastWrite`tfirst16bytes"
Get-ChildItem -Path $dst -Recurse -Filter *.db | ForEach-Object {
  try {
    $fs = [System.IO.File]::ReadAllBytes($_.FullName)
    $head = ''
    if ($fs.Length -ge 16) {
      $head = ($fs[0..15] | ForEach-Object { $_.ToString('x2') }) -join ''
    }
    $lines += ("{0}`t{1}`t{2}`t{3}" -f $_.Name, $fs.Length, $_.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss'), $head)
  } catch {}
}
$lines | Set-Content -Path (Join-Path $dst 'db-fingerprint.txt') -Encoding UTF8

# 6) 把最近 3000 行日志单独抽一份，方便快速看
$log = Join-Path $env:LOCALAPPDATA 'FeverGames\FeverGamesInstaller\logs\FeverGamesInstallerLog.txt'
if (Test-Path $log) {
  Get-Content -Path $log -Tail 3000 | Set-Content -Path (Join-Path $dst 'launcher-log-tail3000.txt') -Encoding UTF8
}

# 7) 打包
$zip = Join-Path $desktop ("EggyLogin-collect-{0}.zip" -f $stamp)
Compress-Archive -Path $root -DestinationPath $zip -Force

Write-Host ""
Write-Host "OK. zip -> $zip" -ForegroundColor Green
Write-Host "stage=$Stage  desktop=$desktop"
Write-Host "launcher-logs: $ok1 / unisdk: $ok2 / mpay: $ok3"
Write-Host "把这个 zip 发给我即可（里面含启动器日志、mpay 凭据库、注册表导出）。"
Write-Host ""
Write-Host "注意：FeverGamesInstallerLog.txt 里有你的登录 sid（等于临时登录凭证）。" -ForegroundColor Yellow
Write-Host "      介意的话，事后在启动器里退出登录/改密码即可让它失效。" -ForegroundColor Yellow
