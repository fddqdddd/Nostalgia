@echo off
setlocal EnableExtensions
rem Меню читает stdin через set /p. chcp ломает перенаправленный ввод,
rem поэтому включаем UTF-8 только в настоящем интерактивном терминале.
rem Важно: без "<nul" — иначе stdin всегда считается перенаправлённым.
powershell -NoProfile -Command "exit [int][Console]::IsInputRedirected"
if errorlevel 1 goto :no_utf8_cp
chcp 65001 >nul
:no_utf8_cp
title НОСТАЛЬГИЯ: .nos ^>^> .exe

set "ROOT=%~dp0"

rem Если передали аргументы - работаем как обычный компилятор без меню.
if not "%~1"=="" goto :run_args

:menu
cls
echo.
echo   ============================================
echo        НОСТАЛЬГИЯ - компилятор мемного C++
echo   ============================================
echo.
echo   1 - .nos ^>^> .exe   (перевести, собрать exe и удалить cpp)
echo   2 - help            (команды + файл .txt)
echo   3 - rules           (правила языка)
echo   4 - i_am_an_ideot   (шутка компилятора)
echo   5 - quit            (выход)
echo.
set "CHOICE="
set /p "CHOICE=Выбери 1-5: "

set "CHOICE=%CHOICE: =%"
if "%CHOICE%"=="1" goto :translate
if "%CHOICE%"=="2" goto :help
if "%CHOICE%"=="3" goto :rules
if "%CHOICE%"=="4" goto :idiot
if "%CHOICE%"=="5" goto :quit

echo.
echo   Нет такого пункта. Только 1-5.
echo.
set /p "NOS_DUMMY=Нажми Enter, чтобы продолжить..."
goto :menu

:translate
echo.
echo   Создаём .exe из .nos. Временный .cpp будет удалён.
echo.
set "NOS_SOURCE="
set /p "NOS_SOURCE=Путь к .nos файлу: "

rem Пустая строка или только пробелы - считаем, что файл не введён.
set "NOS_TEST=%NOS_SOURCE:"=%"
set "NOS_TEST=%NOS_TEST: =%"
if not defined NOS_TEST (
    echo   Файл не введён.
    echo.
    set /p "NOS_DUMMY=Нажми Enter, чтобы продолжить..."
    goto :menu
)
set "NOS_SOURCE=%NOS_SOURCE:"=%"

powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%nostalgia.ps1" "%NOS_SOURCE%" -Build <nul
set "NOS_EXIT=%ERRORLEVEL%"
echo.
set /p "NOS_DUMMY=Нажми Enter, чтобы продолжить..."
goto :menu

:help
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%nostalgia.ps1" -Help <nul
set "NOS_EXIT=%ERRORLEVEL%"
echo.
set /p "NOS_DUMMY=Нажми Enter, чтобы продолжить..."
goto :menu

:rules
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%nostalgia.ps1" -Rules <nul
set "NOS_EXIT=%ERRORLEVEL%"
echo.
set /p "NOS_DUMMY=Нажми Enter, чтобы продолжить..."
goto :menu

:idiot
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%nostalgia.ps1" -Idiot <nul
set "NOS_EXIT=%ERRORLEVEL%"
echo.
set /p "NOS_DUMMY=Нажми Enter, чтобы продолжить..."
goto :menu

:quit
echo.
echo   Пока. Ностальгия останется.
echo.
endlocal & exit /b 0

:run_args
powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%nostalgia.ps1" %* -Build <nul
set "NOS_EXIT=%ERRORLEVEL%"
if /i not "%NOS_NO_PAUSE%"=="1" pause
endlocal & exit /b %NOS_EXIT%
