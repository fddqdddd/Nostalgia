@echo off
setlocal EnableExtensions
chcp 65001 >nul

set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"

powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\install.ps1" %*
set "EXIT_CODE=%ERRORLEVEL%"
echo.
if not "%NOS_NO_PAUSE%"=="1" pause
exit /b %EXIT_CODE%
