@echo off
setlocal enabledelayedexpansion
chcp 65001 >nul

rem 用法：install.bat <工程名> [release]
rem   install.bat WebFilm
rem   install.bat WebFilm release
rem
rem 依赖 DevEco Studio 26（已安装在 F:\Program Files\Huawei\DevEco Studio）。
rem 构建前会先同步本地 HAR 模块到 oh_modules（复制目录，避免符号链接被安全软件拦截）。

set PROJECT=%1
set MODE=%2
if "%PROJECT%"=="" (
  echo 用法: install.bat ^<工程名^> [release]
  exit /b 1
)
if not "%MODE%"=="release" set MODE=debug

set DEVECO=F:\Program Files\Huawei\DevEco Studio
if not exist "%DEVECO%\tools\hvigor\bin\hvigorw.bat" (
  echo 找不到 DevEco Studio：%DEVECO%
  exit /b 1
)

set JAVA_HOME=%DEVECO%\jbr
set NODE_HOME=%DEVECO%\tools\node
set DEVECO_SDK_HOME=%DEVECO%\sdk
set PATH=%NODE_HOME%;%PATH%

if /i "%PROJECT%"=="WebFilm" (
  if exist "%~dp0sync-modules.ps1" (
    echo === 同步本地模块 ===
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0sync-modules.ps1"
  )
)

echo === 构建 %PROJECT% (%MODE%) ===
pushd "%~dp0%PROJECT%"
call "%DEVECO%\tools\hvigor\bin\hvigorw.bat" --mode module -p product=default -p buildMode=%MODE% assembleHap --no-daemon
if errorlevel 1 (
  popd
  echo 构建失败
  exit /b 1
)
popd

set HAP=
for /r "%~dp0%PROJECT%\entry\build" %%f in (*-signed.hap) do set HAP=%%f
if "%HAP%"=="" (
  for /r "%~dp0%PROJECT%\entry\build" %%f in (*.hap) do set HAP=%%f
)
if "%HAP%"=="" (
  echo 未找到生成的 .hap
  exit /b 1
)

echo === 安装 %HAP% ===
"%DEVECO%\sdk\default\openharmony\toolchains\hdc.exe" install -r "%HAP%"
if errorlevel 1 (
  echo 安装失败：请确认已连接鸿蒙设备并开启 USB 调试，且在 DevEco Studio 里完成自动签名。
  exit /b 1
)
echo 完成。
endlocal
