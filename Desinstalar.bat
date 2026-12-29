@echo off
setlocal DisableDelayedExpansion
title FIRMA 2.6.2 - Desinstalar
cd /d "%~dp0"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0Firma.ps1" -Mode uninstall %*
set "rc=%errorlevel%"
if "%~1"=="" pause
exit /b %rc%
