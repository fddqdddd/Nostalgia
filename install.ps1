#requires -Version 5.1
<#
    Установщик НОСТАЛЬГИИ.
    Копирует компилятор в %LOCALAPPDATA%\Nostalgia и добавляет в PATH пользователя.
#>
[CmdletBinding()]
param(
    [switch]$Uninstall
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }
$OutputEncoding = [System.Text.Encoding]::UTF8

$installDir = Join-Path $env:LOCALAPPDATA 'Nostalgia'
$sourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path

function Get-UserPath {
    $raw = [Environment]::GetEnvironmentVariable('Path', 'User')
    if ($null -eq $raw) { return '' }
    return [string]$raw
}

function Set-UserPath([string]$value) {
    [Environment]::SetEnvironmentVariable('Path', $value, 'User')
}

function Add-ToUserPath([string]$dir) {
    $parts = @((Get-UserPath) -split ';' | Where-Object { $_ -and $_.Trim() -ne '' })
    $norm = $dir.TrimEnd('\').ToLowerInvariant()
    foreach ($p in $parts) {
        if ($p.TrimEnd('\').ToLowerInvariant() -eq $norm) {
            Write-Host "[OK] PATH уже содержит: $dir"
            return
        }
    }
    $new = (($parts + $dir) -join ';')
    Set-UserPath $new
    Write-Host "[OK] Добавлено в PATH пользователя: $dir"
}

function Remove-FromUserPath([string]$dir) {
    $norm = $dir.TrimEnd('\').ToLowerInvariant()
    $parts = @((Get-UserPath) -split ';' | Where-Object { $_ -and $_.Trim() -ne '' } | Where-Object { $_.TrimEnd('\').ToLowerInvariant() -ne $norm })
    Set-UserPath ($parts -join ';')
    Write-Host "[OK] Удалено из PATH пользователя: $dir"
}

if ($Uninstall) {
    Write-Host 'НОСТАЛЬГИЯ — удаление'
    Write-Host ''
    Remove-FromUserPath $installDir
    if (Test-Path -LiteralPath $installDir) {
        Remove-Item -LiteralPath $installDir -Recurse -Force
        Write-Host "[OK] Удалена папка: $installDir"
    } else {
        Write-Host "[OK] Папка уже отсутствует: $installDir"
    }
    Write-Host ''
    Write-Host 'Готово. НОСТАЛЬГИЯ удалена. 2007 год скучает.'
    exit 0
}

Write-Host 'НОСТАЛЬГИЯ — установка'
Write-Host ''
Write-Host "Источник:  $sourceDir"
Write-Host "Установка: $installDir"
Write-Host ''

$files = @(
    'nostalgia.ps1',
    'nostalgia.cmd',
    'nostalgia.h',
    'diagnostics.json',
    'README.md',
    'base.txt',
    'GITHUB.md',
    '.gitignore',
    'install.ps1',
    'install.cmd',
    'install-vscode.ps1',
    'install-vscode.cmd'
)

$required = @('nostalgia.ps1', 'nostalgia.cmd', 'nostalgia.h', 'diagnostics.json')
foreach ($f in $required) {
    $src = Join-Path $sourceDir $f
    if (-not (Test-Path -LiteralPath $src -PathType Leaf)) {
        throw "Не найден обязательный файл для установки: $src"
    }
}

$srcFull = [System.IO.Path]::GetFullPath($sourceDir).TrimEnd('\').ToLowerInvariant()
$dstFull = [System.IO.Path]::GetFullPath($installDir).TrimEnd('\').ToLowerInvariant()
New-Item -ItemType Directory -Force -Path $installDir | Out-Null

if ($srcFull -ne $dstFull) {
    foreach ($f in $files) {
        $src = Join-Path $sourceDir $f
        if (-not (Test-Path -LiteralPath $src -PathType Leaf)) {
            Write-Host "[!] Пропущен (нет файла): $f"
            continue
        }
        Copy-Item -LiteralPath $src -Destination (Join-Path $installDir $f) -Force
        Write-Host "[OK] Скопирован: $f"
    }
} else {
    Write-Host "[OK] Источник и папка установки совпадают — копирование пропущено."
}

# Примеры (необязательно, но полезно)
$examplesSrc = Join-Path $sourceDir 'examples'
$examplesDst = Join-Path $installDir 'examples'
if (Test-Path -LiteralPath $examplesSrc -PathType Container) {
    New-Item -ItemType Directory -Force -Path $examplesDst | Out-Null
    Get-ChildItem -LiteralPath $examplesSrc -File | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $examplesDst $_.Name) -Force
    }
    Write-Host "[OK] Скопированы примеры"
}

# Поддержка VS Code (подсветка/иконки)
$vsSrc = Join-Path $sourceDir 'vscode-nostalgia'
$vsDst = Join-Path $installDir 'vscode-nostalgia'
if (Test-Path -LiteralPath $vsSrc -PathType Container) {
    Copy-Item -LiteralPath $vsSrc -Destination $vsDst -Recurse -Force
    Write-Host "[OK] Скопирована поддержка VS Code"
}

Add-ToUserPath $installDir

# Проверка g++
$gpp = $null
try { $gpp = (Get-Command g++.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source } catch { }
if (-not $gpp) {
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'nostalgia\mingw64\bin\g++.exe'),
        'C:\mingw64\bin\g++.exe',
        'C:\msys64\mingw64\bin\g++.exe'
    )
    foreach ($c in $candidates) { if (Test-Path -LiteralPath $c -PathType Leaf) { $gpp = $c; break } }
}

Write-Host ''
if ($gpp) {
    Write-Host "[OK] g++ найден: $gpp"
} else {
    Write-Host "[!] g++ не найден. Компиляция .nos -> .cpp работать будет, а сборка .exe — нет."
    Write-Host "    Установи MinGW-w64 и добавь g++.exe в PATH или в %LOCALAPPDATA%\nostalgia\mingw64\bin."
}

Write-Host ''
Write-Host 'Установка завершена.'
Write-Host 'Открой новый терминал и запусти:'
Write-Host '  nostalgia.cmd examples\test.nos -Build'
Write-Host ''
Write-Host 'Удаление:'
Write-Host '  powershell -NoProfile -ExecutionPolicy Bypass -File "%LOCALAPPDATA%\Nostalgia\install.ps1" -Uninstall'
