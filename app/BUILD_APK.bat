@echo off
title Sanketak - APK banao
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\build_apk.ps1"
echo.
pause
