#requires -Version 5.1
<#
    Устанавливает расширение подсветки НОСТАЛЬГИИ для VS Code.

    Важно: просто скопировать папку в .vscode\extensions НЕДОСТАТОЧНО —
    VS Code читает extensions.json, и без записи там расширение не грузится.
    Поэтому собирается настоящий .vsix и ставится через code --install-extension.
#>
[CmdletBinding()]
param([switch]$Check)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$project = Split-Path -Parent $MyInvocation.MyCommand.Path
$source = Join-Path $project 'vscode-nostalgia'
$extensionName = 'nostalgia-language'
$extensionId = 'nostalgia.nostalgia-language'
$version = '1.2.0'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$expectedTypeName = 'Великий и неповторимый .nos'
$nosProgId = 'Nostalgia.Source'
$iconThemeId = 'nostalgia-icons'

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class NostalgiaShell {
    [DllImport("shell32.dll")]
    public static extern void SHChangeNotify(int eventId, uint flags, IntPtr item1, IntPtr item2);
}
'@

function Update-ShellAssociations {
    try {
        # SHCNE_ASSOCCHANGED + SHCNF_FLUSH: пусть Проводник сразу перечитает тип .nos.
        [NostalgiaShell]::SHChangeNotify(0x08000000, 0x1000, [IntPtr]::Zero, [IntPtr]::Zero)
        return $true
    }
    catch { return $false }
}

function Test-NosTypeName {
    try {
        $ext = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Software\Classes\.nos')
        if (-not $ext) { return $false }
        $progId = [string]$ext.GetValue('')
        $ext.Close()
        if ([string]::IsNullOrWhiteSpace($progId)) { return $false }
        $prog = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey(('Software\Classes\' + $progId))
        if (-not $prog) { return $false }
        $name = [string]$prog.GetValue('')
        $friendly = [string]$prog.GetValue('FriendlyTypeName')
        $prog.Close()
        if ($name -eq $expectedTypeName -or $friendly -eq $expectedTypeName) { return $true }
        $sfa = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Software\Classes\SystemFileAssociations\.nos')
        if (-not $sfa) { return $false }
        $name2 = [string]$sfa.GetValue('')
        $friendly2 = [string]$sfa.GetValue('FriendlyTypeName')
        $sfa.Close()
        return ($name2 -eq $expectedTypeName -or $friendly2 -eq $expectedTypeName)
    }
    catch { return $false }
}

function Set-NosTypeName {
    param([string]$EditorCommand)
    try {
        $classes = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Software\Classes')
        $ext = $classes.CreateSubKey('.nos')
        $ext.SetValue('', $nosProgId)
        $ext.Close()

        $prog = $classes.CreateSubKey($nosProgId)
        $prog.SetValue('', $expectedTypeName)
        $prog.SetValue('FriendlyTypeName', $expectedTypeName)
        $command = if ($EditorCommand) {
            '"' + $EditorCommand + '" "%1"'
        }
        else {
            '"' + (Join-Path $env:WINDIR 'notepad.exe') + '" "%1"'
        }
        $open = $prog.CreateSubKey('shell\open\command')
        $open.SetValue('', $command)
        $open.Close()
        $prog.Close()

        $sfa = $classes.CreateSubKey('SystemFileAssociations\.nos')
        $sfa.SetValue('', $expectedTypeName)
        $sfa.SetValue('FriendlyTypeName', $expectedTypeName)
        $sfa.Close()
        $classes.Close()

        Update-ShellAssociations | Out-Null
        Write-Host ('  OK: тип файла .nos = ' + $expectedTypeName)
        return $true
    }
    catch {
        Write-Host ('  НЕ УДАЛОСЬ записать тип .nos: ' + $_.Exception.Message)
        return $false
    }
}

if (-not (Test-Path -LiteralPath $source -PathType Container)) {
    Write-Host '[ОШИБКА] Папка vscode-nostalgia не найдена.'
    exit 1
}

# --- CLI всех похожих редакторов ---
$codes = @()
foreach ($name in @('code', 'code-insiders', 'code-oss', 'codium')) {
    $cmd = Get-Command $name -ErrorAction SilentlyContinue
    if ($cmd) { $codes += [pscustomobject]@{ Name = $name; Path = $cmd.Source } }
}

# --- папки расширений ---
$roots = @()
foreach ($candidate in @('.vscode', '.vscode-insiders', '.vscode-oss')) {
    $p = Join-Path $env:USERPROFILE $candidate
    if (Test-Path -LiteralPath $p -PathType Container) { $roots += $p }
}
if ($roots.Count -eq 0) { $roots += (Join-Path $env:USERPROFILE '.vscode') }

function Invoke-Code {
    param([string]$Exe, [string[]]$Arguments)
    # code.cmd пишет предупреждения в stderr, а при $ErrorActionPreference='Stop'
    # PowerShell 5.1 превращает это в terminating error. Временно смягчаем.
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $out = & $Exe @Arguments 2>&1 | Out-String
        return [pscustomobject]@{ Out = $out; Code = $LASTEXITCODE }
    }
    finally { $ErrorActionPreference = $old }
}

Write-Host 'НОСТАЛЬГИЯ: установка подсветки для VS Code'
Write-Host ''

# ------------------------------------------------------------------ проверка
if ($Check) {
    $ok = $true
    $installedIds = @()
    $iconContributionOk = $false
    foreach ($c in $codes) {
        $list = (Invoke-Code -Exe $c.Path -Arguments @('--list-extensions')).Out
        $installedIds += @($list -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    }

    foreach ($root in $roots) {
        $extRoot = Join-Path $root 'extensions'
        $folders = @(Join-Path $extRoot $extensionName)
        if (Test-Path -LiteralPath $extRoot -PathType Container) {
            $folders += @(Get-ChildItem -LiteralPath $extRoot -Directory |
                Where-Object { $_.Name -like ($extensionId + '-*') } |
                ForEach-Object { $_.FullName })
        }
        $folderOk = $false
        $versionOk = $false
        foreach ($f in $folders) {
            $manifestPath = Join-Path $f 'package.json'
            if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
                $folderOk = $true
                $installedManifest = [System.IO.File]::ReadAllText($manifestPath, [System.Text.Encoding]::UTF8)
                if ($installedManifest -match ('"version"\s*:\s*"' + [regex]::Escape($version) + '"')) { $versionOk = $true }
                if ($installedManifest -match [regex]::Escape($iconThemeId)) { $iconContributionOk = $true }
            }
        }
        if (-not $versionOk) { $ok = $false }

        $registered = $false
        $ej = Join-Path $extRoot 'extensions.json'
        if (Test-Path -LiteralPath $ej -PathType Leaf) {
            $text = [System.IO.File]::ReadAllText($ej, [System.Text.Encoding]::UTF8)
            if ($text -match '"nostalgia-language"|"nostalgia\.nostalgia-language"') { $registered = $true }
        }
        if ($installedIds -contains $extensionId) { $registered = $true }

        $status = if ($folderOk -and $registered -and $versionOk) { ('установлено ' + $version + ' и зарегистрировано') } else { 'НЕ установлено или старая версия' }
        if (-not ($folderOk -and $registered -and $versionOk)) { $ok = $false }
        Write-Host ("  " + $extRoot + " — " + $status)
    }

    $settingsPaths = @()
    $settingsPath = Join-Path (Join-Path $project '.vscode') 'settings.json'
    if (Test-Path -LiteralPath $settingsPath -PathType Leaf) { $settingsPaths += $settingsPath }
    foreach ($candidate in @(
            (Join-Path $env:APPDATA 'Code\User\settings.json'),
            (Join-Path $env:APPDATA 'Code - Insiders\User\settings.json'),
            (Join-Path $env:APPDATA 'Code - OSS\User\settings.json'),
            (Join-Path $env:APPDATA 'VSCodium\User\settings.json'),
            (Join-Path $env:USERPROFILE '.vscode\settings.json'))) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $settingsPaths += $candidate }
    }
    $assocOk = $false
    $iconOk = $false
    foreach ($settingsPath in $settingsPaths) {
        $settingsText = [System.IO.File]::ReadAllText($settingsPath, [System.Text.Encoding]::UTF8)
        $has = $settingsText -match '"\*\.nos"\s*:\s*"nostalgia"'
        $icon = $settingsText -match '"workbench\.iconTheme"\s*:\s*"' + [regex]::Escape($iconThemeId) + '"'
        Write-Host ("  " + $settingsPath + " — " + $(if ($has) { 'ассоциация есть' } else { 'ассоциации НЕТ' }) + ", " + $(if ($icon) { 'иконка включена' } else { 'иконка НЕ включена' }))
        if ($has) { $assocOk = $true }
        if ($icon) { $iconOk = $true }
    }
    if (-not $assocOk) { $ok = $false }
    if (-not $iconOk) { $ok = $false }
    Write-Host ("  тема иконок в расширении — " + $(if ($iconContributionOk) { 'есть' } else { 'НЕТ' }))
    if (-not $iconContributionOk) { $ok = $false }

    $typeOk = Test-NosTypeName
    Write-Host ("  тип файла .nos — " + $(if ($typeOk) { $expectedTypeName } else { 'НЕ настроен' }))
    if (-not $typeOk) { $ok = $false }

    Write-Host ''
    if ($ok) { Write-Host 'Всё на месте.' } else { Write-Host 'Проблема найдена. Запусти install-vscode.cmd без -Check.' }
    if (-not $ok) { exit 1 }
    exit 0
}

# ------------------------------------------------------------------ чистим старое
foreach ($root in $roots) {
    $extRoot = Join-Path $root 'extensions'
    $olds = @(Join-Path $extRoot $extensionName)
    if (Test-Path -LiteralPath $extRoot -PathType Container) {
        $olds += @(Get-ChildItem -LiteralPath $extRoot -Directory |
            Where-Object { $_.Name -eq $extensionName -or $_.Name -like ($extensionId + '-*') } |
            ForEach-Object { $_.FullName })
    }
    foreach ($old in ($olds | Select-Object -Unique)) {
        if (Test-Path -LiteralPath $old -PathType Container) {
            Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    $ej = Join-Path $extRoot 'extensions.json'
    if (Test-Path -LiteralPath $ej -PathType Leaf) {
        try {
            $parsed = [System.IO.File]::ReadAllText($ej, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            $keep = @()
            foreach ($e in @($parsed)) {
                $id = if ($e.identifier) { [string]$e.identifier.id } else { '' }
                $rel = [string]$e.relativeLocation
                if ($id -ne $extensionId -and $rel -ne $extensionName) { $keep += $e }
            }
            # ВСЕГДА массив, даже если остался один/ни одного элемент.
            $json = '[' + (($keep | ForEach-Object { $_ | ConvertTo-Json -Depth 10 -Compress }) -join ',') + ']'
            [System.IO.File]::WriteAllText($ej, $json, $utf8)
        }
        catch { Write-Host ('  [WARN] не удалось почистить extensions.json: ' + $_.Exception.Message) }
    }
}

# ------------------------------------------------------------------ сборка VSIX
$stage = Join-Path ([System.IO.Path]::GetTempPath()) ('nos-vsix-' + [guid]::NewGuid().ToString('N'))
$zip = $stage + '.zip'
$vsix = Join-Path ([System.IO.Path]::GetTempPath()) ('nostalgia-language-' + $version + '.vsix')
try {
    New-Item -ItemType Directory -Path $stage -Force | Out-Null
    Copy-Item -LiteralPath $source -Destination (Join-Path $stage 'extension') -Recurse -Force

    $manifest = @'
<?xml version="1.0" encoding="utf-8"?>
<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011" xmlns:d="http://schemas.microsoft.com/developer/vsx-schema-design/2011">
  <Metadata>
    <Identity Id="nostalgia-language" Version="1.2.0" Language="en-US" Publisher="nostalgia" />
    <DisplayName>НОСТАЛЬГИЯ (.nos)</DisplayName>
    <Description xml:space="preserve">Подсветка синтаксиса мемного C++ — языка НОСТАЛЬГИЯ</Description>
  </Metadata>
  <Installation>
    <InstallationTarget Id="Microsoft.VisualStudio.Code"/>
  </Installation>
  <Dependencies/>
  <Assets>
    <Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true" />
  </Assets>
</PackageManifest>
'@
    $contentTypes = @'
<?xml version="1.0" encoding="utf-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="json" ContentType="application/json"/>
  <Default Extension="vsixmanifest" ContentType="text/xml"/>
  <Default Extension="xml" ContentType="text/xml"/>
  <Default Extension="md" ContentType="text/markdown"/>
  <Default Extension="svg" ContentType="image/svg+xml"/>
</Types>
'@
    [System.IO.File]::WriteAllText((Join-Path $stage 'extension.vsixmanifest'), $manifest, $utf8)
    [System.IO.File]::WriteAllText((Join-Path $stage '[Content_Types].xml'), $contentTypes, $utf8)

    # Compress-Archive теряет файлы в квадратных скобках — собираем архив через .NET.
    $archive = [System.IO.Compression.ZipFile]::Open($zip, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($name in @('extension.vsixmanifest', '[Content_Types].xml')) {
            $full = Join-Path $stage $name
            if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { throw ('нет файла ' + $full) }
            $bytes = [System.IO.File]::ReadAllBytes($full)
            $entry = $archive.CreateEntry($name)
            $stream = $entry.Open()
            try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Dispose() }
        }
        $extFolder = Join-Path $stage 'extension'
        foreach ($file in (Get-ChildItem -LiteralPath $extFolder -Recurse -File)) {
            $rel = $file.FullName.Substring($extFolder.Length).TrimStart('\').Replace('\', '/')
            $bytes = [System.IO.File]::ReadAllBytes($file.FullName)
            $entry = $archive.CreateEntry('extension/' + $rel)
            $stream = $entry.Open()
            try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Dispose() }
        }
    }
    finally { $archive.Dispose() }

    if (Test-Path -LiteralPath $vsix) { Remove-Item -LiteralPath $vsix -Force }
    Move-Item -LiteralPath $zip -Destination $vsix -Force
    Write-Host ("  VSIX собран: " + $vsix)
}
catch {
    Write-Host ('[ОШИБКА] Не удалось собрать .vsix: ' + $_.Exception.Message)
    exit 1
}

# ------------------------------------------------------------------ установка
$failed = $false
$installedByCli = $false
foreach ($c in $codes) {
    try {
        $out = (Invoke-Code -Exe $c.Path -Arguments @('--install-extension', $vsix, '--force')).Out
        # code.cmd иногда возвращает ненулевой код из-за безобидного предупреждения
        # сканера во время распаковки. Верим списку установленных, а не коду.
        $list = (Invoke-Code -Exe $c.Path -Arguments @('--list-extensions')).Out
        $found = @($list -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ieq $extensionId }).Count -gt 0
        if ($found) {
            Write-Host ("  OK (" + $c.Name + "): расширение установлено через CLI")
            $installedByCli = $true
        }
        else {
            Write-Host ("  CLI " + $c.Name + " не подтвердил установку: " + $out.Trim())
        }
    }
    catch {
        $failed = $true
        Write-Host ("  НЕ УДАЛОСЬ через " + $c.Name + ": " + $_.Exception.Message)
    }
}

# Ручной запасной вариант, если code CLI не нашёлся.
if (-not $installedByCli) {
    foreach ($root in $roots) {
        $extRoot = Join-Path $root 'extensions'
        $extDir = Join-Path $extRoot $extensionName
        try {
            if (-not (Test-Path -LiteralPath $extRoot -PathType Container)) {
                New-Item -ItemType Directory -Path $extRoot -Force | Out-Null
            }
            Copy-Item -LiteralPath $source -Destination $extDir -Recurse -Force

            $ej = Join-Path $extRoot 'extensions.json'
            $entries = @()
            if (Test-Path -LiteralPath $ej -PathType Leaf) {
                $parsed = [System.IO.File]::ReadAllText($ej, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
                foreach ($e in @($parsed)) { $entries += $e }
            }
            $loc = '/' + $extDir.Replace('\', '/')
            $entries += [pscustomobject][ordered]@{
                identifier       = [pscustomobject][ordered]@{ id = $extensionId }
                version          = $version
                location         = [pscustomobject][ordered]@{ '$mid' = 1; path = $loc; scheme = 'file' }
                relativeLocation = $extensionName
                metadata         = [pscustomobject][ordered]@{
                    installedTimestamp = [long]([DateTime]::UtcNow.Subtract([datetime]'1970-01-01').TotalMilliseconds)
                    pinned             = $false
                    source             = 'vsix'
                }
            }
            $json = '[' + (($entries | ForEach-Object { $_ | ConvertTo-Json -Depth 10 -Compress }) -join ',') + ']'
            [System.IO.File]::WriteAllText($ej, $json, $utf8)
            Write-Host ("  OK (вручную): " + $extDir)
        }
        catch {
            $failed = $true
            Write-Host ("  НЕ УДАЛОСЬ: " + $extDir + " — " + $_.Exception.Message)
        }
    }
}

# ------------------------------------------------------------------ ассоциация *.nos
function Set-NosAssociation {
    param([string]$SettingsPath, [string]$Folder)
    try {
        if (-not (Test-Path -LiteralPath $Folder -PathType Container)) {
            New-Item -ItemType Directory -Path $Folder -Force | Out-Null
        }
        $settings = @{}
        if (Test-Path -LiteralPath $SettingsPath -PathType Leaf) {
            $existing = [System.IO.File]::ReadAllText($SettingsPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            foreach ($prop in $existing.PSObject.Properties) { $settings[$prop.Name] = $prop.Value }
        }
        if (-not $settings.ContainsKey('files.associations')) { $settings['files.associations'] = @{} }
        elseif ($settings['files.associations'] -is [pscustomobject]) {
            $assoc = @{}
            foreach ($prop in $settings['files.associations'].PSObject.Properties) { $assoc[$prop.Name] = $prop.Value }
            $settings['files.associations'] = $assoc
        }
        $settings['files.associations']['*.nos'] = 'nostalgia'
        $settings['workbench.iconTheme'] = $iconThemeId
        [System.IO.File]::WriteAllText($SettingsPath, ($settings | ConvertTo-Json -Depth 20), $utf8)
        Write-Host ("  OK: " + $SettingsPath + " (ассоциация + иконка)")
    }
    catch {
        $script:failed = $true
        Write-Host ("  НЕ УДАЛОСЬ записать " + $SettingsPath + " — " + $_.Exception.Message)
    }
}

foreach ($root in $roots) {
    Set-NosAssociation -SettingsPath (Join-Path $root 'settings.json') -Folder $root
}

# Пользовательские настройки VS Code на Windows лежат в %APPDATA%\Code\User,
# а не в ~/.vscode. Пишем туда тоже, чтобы ассоциация работала даже когда
# открыт отдельный файл без папки проекта.
$userSettings = @()
foreach ($candidate in @(
        (Join-Path $env:APPDATA 'Code\User\settings.json'),
        (Join-Path $env:APPDATA 'Code - Insiders\User\settings.json'),
        (Join-Path $env:APPDATA 'Code - OSS\User\settings.json'),
        (Join-Path $env:APPDATA 'VSCodium\User\settings.json'))) {
    if ($userSettings -notcontains $candidate) { $userSettings += $candidate }
}
foreach ($settingsPath in $userSettings) {
    # Не создаём лишние папки для редакторов, которых нет на машине.
    $dataDir = Split-Path -Parent (Split-Path -Parent $settingsPath)
    if (Test-Path -LiteralPath $dataDir -PathType Container) {
        Set-NosAssociation -SettingsPath $settingsPath -Folder (Split-Path -Parent $settingsPath)
    }
}

Set-NosAssociation -SettingsPath (Join-Path (Join-Path $project '.vscode') 'settings.json') -Folder (Join-Path $project '.vscode')

# Тип файла в Проводнике Windows: «Великий и неповторимый .nos».
$editorCommand = if ($codes.Count -gt 0) { [string]$codes[0].Path } else { '' }
if (-not (Set-NosTypeName -EditorCommand $editorCommand)) { $failed = $true }

Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $vsix -Force -ErrorAction SilentlyContinue

Write-Host ''
if ($failed) { exit 1 }
Write-Host 'Готово. Перезапусти VS Code (Ctrl+Shift+P → Developer: Reload Window).'
Write-Host 'Проверка: install-vscode.cmd -Check'
