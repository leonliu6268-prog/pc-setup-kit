@echo off
chcp 65001 >nul
echo 此入口打开 QQ 官方安装界面。请选自定义安装并将目录设为 D:\Apps\QQ。
echo 已装 QQ 时请勿重复安装；可直接使用已安装版本。
start "" "%~dp0QQ.exe"
