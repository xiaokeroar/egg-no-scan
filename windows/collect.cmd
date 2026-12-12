@echo off
setlocal
chcp 65001 >nul
title 蛋仔免扫码 - Windows 日志采集

set "STAGE=%~1"
if "%STAGE%"=="" (
  echo.
  echo   1 = 登录前（启动器和游戏都还没开）
  echo   2 = 扫码进游戏之后（游戏和启动器都已退出）
  echo   3 = 重启验证之后（游戏和启动器都已退出）
  echo.
  set /p STAGE=请输入阶段 1/2/3: 
)
if "%STAGE%"=="" set "STAGE=0"

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0collect.ps1" -Stage %STAGE%
echo.
pause
