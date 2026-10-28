@echo off
chcp 65001 >nul
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\工具\Install.ps1" -Action Environment
if errorlevel 1 (
 echo.
 echo 有项目未完成，请查看窗口和日志；修复网络后可重试。
)
echo.
pause
