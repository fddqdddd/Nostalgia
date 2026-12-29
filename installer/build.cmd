@echo off
setlocal EnableExtensions
cd /d "%~dp0"

where windres >nul 2>nul
if errorlevel 1 (
  echo [ERROR] windres not found. Install MinGW-w64.
  exit /b 1
)
where g++ >nul 2>nul
if errorlevel 1 (
  echo [ERROR] g++ not found. Install MinGW-w64.
  exit /b 1
)

windres resource.rc -O coff -o resource.o
if errorlevel 1 exit /b 1

g++ -municode -O2 -static -s main.cpp resource.o -o Nostalgia-Setup.exe -lshlwapi -lshell32 -lole32 -luuid -lcomctl32 -mwindows
if errorlevel 1 exit /b 1

echo Built: %~dp0Nostalgia-Setup.exe
