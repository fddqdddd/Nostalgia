#requires -Version 5.1
<#
    НОСТАЛЬГИЯ — компилятор мемного C++.
    Пиши мемами, получай C++. Ругается по-человечески.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)][string]$Source,
    [string]$Out,
    [switch]$Check,
    [switch]$Build,
    [switch]$KeepCpp,
    [switch]$Run,
    [switch]$Memes,
    [switch]$Strict,
    [switch]$Quiet,
    [switch]$Help,
    [switch]$Rules,
    [switch]$Idiot
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }
$OutputEncoding = [System.Text.Encoding]::UTF8

$script:BANNER = 'НОСТАЛЬГИЯ 1.2 — компилятор, который помнит 2007 год'
$script:diags = [System.Collections.Generic.List[object]]::new()
$script:literals = [System.Collections.Generic.List[string]]::new()
$script:comments = [System.Collections.Generic.List[string]]::new()
$script:translated = 0
$script:visited = @{}
$script:has13 = $false
$script:hasMat = $false
$script:hasForbidden = $false
$script:needsArtist = $false
$script:needsWindow = $false
$script:needsPause = $false

function Add-Diag {
    param([ValidateSet('error', 'warn', 'info')][string]$Level, [string]$Text)
    $script:diags.Add([pscustomobject]@{ Level = $Level; Text = $Text })
}

# Каталог мемных сообщений: ключ — ситуация, значение — набор вариантов.
$script:catalog = @{}
$catalogPath = Join-Path $PSScriptRoot 'diagnostics.json'
if (Test-Path -LiteralPath $catalogPath -PathType Leaf) {
    try {
        $catalogJson = [System.IO.File]::ReadAllText($catalogPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
        foreach ($prop in $catalogJson.PSObject.Properties) {
            $script:catalog[$prop.Name] = @($prop.Value)
        }
    }
    catch {
        Add-Diag 'warn' '[ВНИМАНИЕ] Каталог диагностики не прочитан. Компилятор будет ругаться своими словами.'
    }
}
else {
    Add-Diag 'warn' '[ВНИМАНИЕ] diagnostics.json не найден. Компилятор будет ругаться своими словами.'
}

function Get-DiagText {
    param([string]$Category, [hashtable]$Tokens = @{})
    $variants = $script:catalog[$Category]
    if (-not $variants -or $variants.Count -eq 0) {
        return "«$Category» — компилятор не нашёл подходящий мем, но ситуация понятна."
    }
    $text = [string]$variants[(Get-Random -Maximum $variants.Count)]
    foreach ($key in $Tokens.Keys) {
        $text = $text.Replace('{' + $key + '}', [string]$Tokens[$key])
    }
    return $text
}

function Find-Mat {
    param([string]$Text)

    if ([string]::IsNullOrEmpty($Text)) { return $false }

    # Слова, которые не должны появляться ни в коде, ни в строках, ни в комментариях.
    # Границы по буквам/цифрам не дают сработать на «херня», «пиздецкий» и т.п.
    $bad = @(
        'xer', 'xui', 'pizda', 'pizdec', 'eban', 'ebuchiy',
        'хуй', 'хуя', 'хуе', 'хер', 'пизда', 'пиздец', 'пизд',
        'ебать', 'ебаный', 'ёбаный', 'сука', 'сукин', 'блядь', 'бля',
        'мудак', 'долбоёб', 'долбоеб', 'говно', 'дерьмо',
        'fuck', 'fucking', 'fucker', 'shit', 'bitch', 'asshole',
        'dick', 'cock', 'cunt', 'piss'
    )
    $parts = foreach ($w in $bad) { [regex]::Escape($w) }
    $pattern = '(?<![\p{L}\p{N}_])(' + ($parts -join '|') + ')(?![\p{L}\p{N}_])'
    return [regex]::IsMatch($Text, $pattern,
        ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor
         [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
}

function Add-CatDiag {
    param(
        [ValidateSet('error', 'warn', 'info')][string]$Level,
        [string]$Category,
        [hashtable]$Tokens = @{}
    )
    Add-Diag $Level ('[' + $Category + '] ' + (Get-DiagText $Category $Tokens))
}

function Get-MemeMap {
    # Ключ = мем в исходнике, значение = нормальный C++.
    # Директива 67 обрабатывается отдельно: у неё может быть аргумент.
    $m = [ordered]@{}

    # --- препроцессор (старые числовые мемы всё ещё работают) ---
    $m['69']        = '#include <vector>'
    $m['228']       = '#include <string>'
    $m['1337']      = '#include <algorithm>'
    $m['1488']      = '#include <cmath>'
    $m['322']       = '#include <map>'
    $m['404']       = '#include <set>'
    $m['80085']     = '#include <queue>'
    $m['073']       = '#include <stack>'
    $m['8008135']   = '#include <bits/stdc++.h>'
    $m['302']       = '#include <cstdlib>'

    # --- типы и модификаторы ---
    $m['плохо']           = 'int'
    $m['инт']             = 'int'
    $m['целое']           = 'int'
    $m['картошка']        = 'int'
    $m['462']             = 'int'
    $m['дабл']            = 'double'
    $m['дробь']           = 'double'
    $m['двойной']         = 'double'
    $m['882']             = 'double'
    $m['поплавок']        = 'float'
    $m['флоат']           = 'float'
    $m['буква']           = 'char'
    $m['чар']             = 'char'
    $m['символ']          = 'char'
    $m['данет']           = 'bool'
    $m['буль']            = 'bool'
    $m['флаг']            = 'bool'
    $m['логика']          = 'bool'
    $m['строка']          = 'string'
    $m['стринг']          = 'string'
    $m['текст']           = 'string'
    $m['пустота']         = 'void'
    $m['вайд']            = 'void'
    $m['сам_себе']        = 'auto'
    $m['авто']            = 'auto'
    $m['константа']       = 'const'
    $m['не_трогай']       = 'const'
    $m['замок']           = 'const'
    $m['констэкспр']      = 'constexpr'
    $m['длинный']         = 'long'
    $m['лонг']            = 'long'
    $m['короткий']        = 'short'
    $m['шорт']            = 'short'
    $m['беззнак']         = 'unsigned'
    $m['статик']          = 'static'
    $m['неподвижный']     = 'static'
    $m['инлайн']          = 'inline'
    $m['виртуальный']     = 'virtual'
    $m['фантом']          = 'virtual'
    $m['перекрой']        = 'override'
    $m['летучий']         = 'volatile'
    $m['шаблон']          = 'template'
    $m['темплейт']        = 'template'
    $m['тип_имя']         = 'typename'
    $m['перечисление']    = 'enum'
    $m['объединение']     = 'union'
    $m['друг']            = 'friend'
    $m['явный']           = 'explicit'

    # --- управляющие конструкции ---
    # Главные мемы: только так теперь пишутся команды.
    $m['древний оракул'] = 'if'
    $m['отнюдь']       = 'else'
    $m['булочкассосиской'] = 'while'
    $m['чайбутерброд'] = 'for'

    # Старые мемы тоже работают — но они всё равно русские.
    # «если» больше не мем: это запрещённое слово, см. проверку ниже.
    $m['есличто']      = 'if'
    $m['ага']          = 'if'
    $m['73']           = 'if'
    $m['иначе']        = 'else'
    $m['не_ага']       = 'else'
    $m['впрочем']      = 'else'
    $m['80']           = 'else'
    $m['аесли']        = 'else if'
    $m['не_ага_ага']   = 'else if'
    $m['пока']         = 'while'
    $m['крути']        = 'while'
    $m['вайл']         = 'while'
    $m['42']           = 'while'
    $m['для']          = 'for'
    $m['фор']          = 'for'
    $m['цикл']         = 'for'
    $m['делай']        = 'do'
    $m['ду']           = 'do'
    $m['ломай']        = 'break'
    $m['брейк']        = 'break'
    $m['побег']        = 'break'
    $m['продолжай']    = 'continue'
    $m['континью']     = 'continue'
    $m['верни']        = 'return'
    $m['ретурн']       = 'return'
    $m['назад']        = 'return'
    $m['домой']        = 'return'
    $m['переключатель'] = 'switch'
    $m['свич']         = 'switch'
    $m['случай']       = 'case'
    $m['кейс']         = 'case'
    $m['по_умолчанию'] = 'default'
    $m['дефолт']       = 'default'
    $m['прыгай']       = 'goto'
    $m['телепорт']     = 'goto'
    $m['да']           = 'true'
    $m['истина']       = 'true'
    $m['тру']          = 'true'
    $m['правда']       = 'true'
    $m['нет']          = 'false'
    $m['ложь']         = 'false'
    $m['фолс']         = 'false'
    $m['нульптр']      = 'nullptr'
    $m['пусто']        = 'nullptr'
    $m['нуль']         = 'NULL'

    # --- новые команды: ввод, мышь, художник, файлы ---
    # Натыкано(Клавиша) разбирается отдельным правилом до замены мемов.
    $m['Натыкано']          = 'kbhit'
    $m['КрыскаЛариска']     = 'GetAsyncKeyState'
    $m['левая кнопка']      = 'VK_LBUTTON'
    $m['правая кнопка']     = 'VK_RBUTTON'
    $m['левая']             = 'VK_LBUTTON'
    $m['правая']            = 'VK_RBUTTON'
    $m['Я художник']        = ''
    $m['круг']              = 'нс_круг'
    $m['квадрат']           = 'нс_квадрат'
    $m['прямоугольник']     = 'нс_квадрат'
    $m['Подложить']         = 'ofstream'
    $m['открыть']           = 'open'
    $m['закрыть']           = 'close'

    # --- окна Win32: создаём окошко, рисуем цветом, крутим события ---
    $m['Окошко']            = 'нс_окно_создать'
    $m['ЗакрытьОкно']       = 'нс_окно_закрыть'
    $m['Красить']           = 'нс_цвет_поставить'
    $m['Залить']            = 'нс_залить'
    $m['Заполнить']         = 'нс_прямоугольник'
    $m['Шар']               = 'нс_шар'
    $m['Черта']             = 'нс_черта'
    $m['Надпись']           = 'нс_надпись'
    $m['Показать']          = 'нс_обновить'
    $m['Живо']              = 'нс_события'
    $m['Нажата']            = 'нс_нажато'
    $m['СоздамХомяка']      = 'нс_хомяк_создать'
    $m['НарисуюХомяков']    = 'нс_хомяки_нарисовать'
    $m['ХомякНажат']        = 'нс_хомяк_нажат'
    $m['Сон']               = 'Sleep'
    $m['ВТекст']            = 'to_string'
    # Ждём нажатия любой клавиши, чтобы окно не захлопнулось.
    $m['Пауза']             = 'нс_пауза()'
    $m['Жди']               = 'нс_пауза()'
    $m['Ждать']             = 'нс_пауза()'

    # стрелки и служебные клавиши для Нажата(...)
    $m['стрелка_вверх']     = 'VK_UP'
    $m['стрелка_вниз']      = 'VK_DOWN'
    $m['стрелка_влево']     = 'VK_LEFT'
    $m['стрелка_вправо']    = 'VK_RIGHT'
    $m['эскейп']            = 'VK_ESCAPE'
    $m['пробел']            = 'VK_SPACE'

    # цвета — обычные RGB-значения из windows.h
    $m['красный']           = 'RGB(255, 0, 0)'
    $m['зелёный']           = 'RGB(0, 180, 0)'
    $m['зеленый']           = 'RGB(0, 180, 0)'
    $m['синий']             = 'RGB(0, 0, 220)'
    $m['голубой']           = 'RGB(0, 180, 255)'
    $m['белый']             = 'RGB(255, 255, 255)'
    $m['чёрный']            = 'RGB(0, 0, 0)'
    $m['черный']            = 'RGB(0, 0, 0)'
    $m['жёлтый']            = 'RGB(255, 220, 0)'
    $m['желтый']            = 'RGB(255, 220, 0)'
    $m['серый']             = 'RGB(120, 120, 120)'
    $m['оранжевый']         = 'RGB(255, 140, 0)'
    $m['фиолетовый']        = 'RGB(150, 0, 200)'
    $m['розовый']           = 'RGB(255, 120, 180)'
    $m['коричневый']        = 'RGB(140, 90, 50)'
    $m['бирюзовый']         = 'RGB(0, 200, 180)'

    # --- функции, классы, исключения ---
    $m['нян кот']      = ''
    $m['нян_кот']      = ''
    $m['функция']      = ''
    $m['метод']        = ''
    $m['главная']      = 'main'
    $m['бабушка']      = 'main'
    $m['точка_входа']  = 'main'
    $m['класс']        = 'class'
    $m['структура']    = 'struct'
    $m['коробка']      = 'struct'
    $m['публично:']    = 'public:'
    $m['для_всех:']    = 'public:'
    $m['приватно:']    = 'private:'
    $m['для_своих:']   = 'private:'
    $m['защищено:']    = 'protected:'
    $m['пространство'] = 'namespace'
    $m['неймспейс']    = 'namespace'
    $m['мир']          = 'namespace'
    $m['юзай стандарт'] = 'using namespace std'
    $m['юзай std']     = 'using namespace std'
    $m['юзай']         = 'using namespace'
    $m['пользуйся']    = 'using namespace'
    $m['пробуй']       = 'try'
    $m['попробуй_ка']  = 'try'
    $m['лови']         = 'catch'
    $m['поймай']       = 'catch'
    $m['бросай']       = 'throw'
    $m['кинь']         = 'throw'
    $m['размер']       = 'sizeof'
    $m['это']          = 'this'
    $m['оператор']     = 'operator'
    $m['создай']       = 'new'
    $m['нью']          = 'new'
    $m['удали']        = 'delete'
    $m['делит']        = 'delete'

    # --- ввод/вывод и стандартная библиотека ---
    $m['печать']        = 'cout'
    $m['выведи']        = 'cout'
    $m['кот']           = 'cout'
    $m['мяу']           = 'cout'
    $m['пиши']          = 'cout'
    $m['вывод']         = 'cout'
    $m['ввод']          = 'cin'
    $m['прочитай']      = 'cin'
    $m['пес']           = 'cin'
    $m['считай']        = 'cin'
    $m['конец_строки']  = 'endl'
    $m['перевод_строки'] = 'endl'
    $m['энда']          = 'endl'
    $m['стандарт::']    = 'std::'
    $m['вектор']        = 'std::vector'
    $m['пара']          = 'std::pair'
    $m['карта']         = 'std::map'
    $m['множество']     = 'std::set'
    $m['гетлайн']       = 'getline'
    $m['утверждай']     = 'assert'

    # --- операторы ---
    # Сравнения из «древнего оракула» — главный вариант.
    $m['близнец']      = '=='
    $m['неть']         = '!='
    $m['выше']         = '>'
    $m['ниже']         = '<'
    $m['старшийбрат']  = '>='
    $m['младшийбрат']  = '<='

    # Старые мемы сравнения тоже остаются.
    $m['плюс']      = '+'
    $m['минус']     = '-'
    $m['умножь']    = '*'
    $m['раздели']   = '/'
    $m['остаток']   = '%'
    $m['равно']     = '=='
    $m['не_равно']  = '!='
    $m['больше']    = '>'
    $m['меньше']    = '<'
    $m['больше_или'] = '>='
    $m['меньше_или'] = '<='
    $m['или']       = '||'
    $m['и']         = '&&'

    return $m
}

function Show-Memes {
    param($Map)
    Write-Host $script:BANNER
    Write-Host ''
    Write-Host 'ПОДКЛЮЧЕНИЯ (67):'
    Write-Host '  67                 = #include <iostream>'
    Write-Host '  67 <vector>        = #include <vector>'
    Write-Host '  67 vector          = #include <vector>'
    Write-Host '  67 "local.h"       = #include "local.h"'
    Write-Host '  67 "utils.nos"     = перевести utils.nos и вставить результат'
    Write-Host ''
    Write-Host 'СЛОВАРЬ МЕМОВ (левая колонка — что пишешь, правая — что получаешь):'
    Write-Host ''
    $rows = foreach ($k in $Map.Keys) {
        [pscustomobject]@{ Meme = $k; Cpp = if ($Map[$k] -eq '') { '(убрать)' } else { $Map[$k] } }
    }
    $rows | Sort-Object Cpp, Meme | Format-Table -AutoSize | Out-Host
    Write-Host 'Комментарии: мем:, кек:, лол:, прикол: → // ; мем_начало … мем_конец → /* … */'
}

function Find-Gpp {
    if ($env:MINGW_GPP) {
        $envGpp = [System.IO.Path]::GetFullPath($env:MINGW_GPP)
        if (Test-Path -LiteralPath $envGpp -PathType Leaf) { return $envGpp }
    }
    $cmd = Get-Command g++.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    foreach ($candidate in @(
            (Join-Path $env:LOCALAPPDATA 'nostalgia\mingw64\bin\g++.exe'),
            'C:\mingw64\bin\g++.exe',
            'C:\MinGW\bin\g++.exe',
            'C:\msys64\mingw64\bin\g++.exe',
            'C:\msys64\mingw32\bin\g++.exe',
            'C:\tools\mingw64\bin\g++.exe')) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }
    return $null
}

function Invoke-Build {
    param([string]$Cpp, [string]$Exe)
    $gpp = Find-Gpp
    if (-not $gpp) {
        Write-Host '[ОШИБКА] g++ не найден. Установи MinGW-w64 или задай MINGW_GPP.'
        return 1
    }
    if (-not $Quiet) {
        Write-Host ('g++: ' + $gpp)
        Write-Host ('Сборка: ' + $Exe)
    }
    # nostalgia.h лежит рядом с компилятором, а .cpp — рядом с исходником.
    # -I нужен, чтобы #include "nostalgia.h" находился откуда угодно.
    & $gpp '-std=c++17' '-O2' '-static-libgcc' '-static-libstdc++' '-finput-charset=UTF-8' '-fexec-charset=UTF-8' '-I' $PSScriptRoot '-o' $Exe $Cpp '-lgdi32'
    $code = $LASTEXITCODE
    if ($code -ne 0) {
        Write-Host ('[ОШИБКА] g++ не принял код. Код выхода: ' + $code)
        return $code
    }
    if (-not $KeepCpp) {
        Remove-Item -LiteralPath $Cpp -Force -ErrorAction SilentlyContinue
    }
    if (-not $Quiet) {
        Write-Host ('Готово: ' + $Exe)
        if ($KeepCpp) { Write-Host ('.cpp оставлен: ' + $Cpp) }
    }
    return 0
}

# g++ на некоторых сборках ругается на русские идентификаторы. Умеем
# переводить их в латиницу; строки и комментарии не трогаем вообще.
# Обычный powershell-хэш не различает регистр, поэтому используем ordinal.
$script:identifierNames = New-Object -TypeName System.Collections.Hashtable -ArgumentList ([System.StringComparer]::Ordinal)
function Set-IdName { param([string]$From, [string]$To) $script:identifierNames[$From] = $To }
Set-IdName 'гг' 'gg'
Set-IdName 'ЖИзни игрока' 'Jizni_Player'
Set-IdName 'Жизни Игрока' 'Jizni_Player'
Set-IdName 'Жизни игрока' 'Jizni_Player'
Set-IdName 'жизни игрока' 'Jizni_Player'
Set-IdName 'Жизни' 'Jizni'
Set-IdName 'жизни' 'jizni'
Set-IdName 'Игрока' 'Player'
Set-IdName 'игрока' 'player'
Set-IdName 'судьба' 'sudba'
Set-IdName 'совет' 'sovet'
Set-IdName 'очки' 'score'
Set-IdName 'нс_пиксель' 'ns_pixel'
Set-IdName 'нс_круг' 'ns_circle'
Set-IdName 'нс_квадрат' 'ns_rectangle'
Set-IdName 'нс_широкий' 'ns_wide'
Set-IdName 'НсОкно' 'NsWindow'
Set-IdName 'нс_окно' 'ns_window'
Set-IdName 'НсХомяк' 'NsHamster'
Set-IdName 'нс_хомяки' 'ns_hamsters'
Set-IdName 'нс_хомяк_клик' 'ns_hamster_click'
Set-IdName 'нс_перерисовать' 'ns_redraw'
Set-IdName 'нс_окно_процедура' 'ns_window_proc'
Set-IdName 'нс_окно_создать' 'ns_window_create'
Set-IdName 'нс_окно_закрыть' 'ns_window_close'
Set-IdName 'нс_события' 'ns_events'
Set-IdName 'нс_цвет_поставить' 'ns_set_color'
Set-IdName 'нс_залить' 'ns_fill'
Set-IdName 'нс_прямоугольник' 'ns_rect'
Set-IdName 'нс_шар' 'ns_ball'
Set-IdName 'нс_черта' 'ns_line'
Set-IdName 'нс_надпись' 'ns_text'
Set-IdName 'нс_обновить' 'ns_refresh'
Set-IdName 'нс_хомяк_создать' 'ns_hamster_create'
Set-IdName 'нс_хомяк_нажат' 'ns_hamster_pressed'
Set-IdName 'нс_хомяки_нарисовать' 'ns_hamsters_draw'
Set-IdName 'нс_нажато' 'ns_key_pressed'
Set-IdName 'нс_пауза' 'ns_pause'
Set-IdName 'нс_кодировка' 'ns_codepage'
Set-IdName 'нс_кодировка_объект' 'ns_codepage_object'
Set-IdName 'цвет' 'color'
Set-IdName 'шрифт' 'font'
Set-IdName 'нажат' 'pressed'
Set-IdName 'подпись' 'label'

$script:translitChars = @{
    'а' = 'a';  'б' = 'b';  'в' = 'v';  'г' = 'g';  'д' = 'd';  'е' = 'e';  'ё' = 'e'
    'ж' = 'zh'; 'з' = 'z';  'и' = 'i';  'й' = 'y';  'к' = 'k';  'л' = 'l';  'м' = 'm'
    'н' = 'n';  'о' = 'o';  'п' = 'p';  'р' = 'r';  'с' = 's';  'т' = 't';  'у' = 'u'
    'ф' = 'f';  'х' = 'kh'; 'ц' = 'ts'; 'ч' = 'ch'; 'ш' = 'sh'; 'щ' = 'sch'
    'ъ' = '';   'ы' = 'y';  'ь' = '';   'э' = 'e';  'ю' = 'yu'; 'я' = 'ya'
}

function Convert-RusToken {
    param([string]$Token)
    if ($script:identifierNames.ContainsKey($Token)) { return [string]$script:identifierNames[$Token] }
    $lower = $Token.ToLowerInvariant()
    if ($script:identifierNames.ContainsKey($lower)) {
        $value = [string]$script:identifierNames[$lower]
        if ($Token -cmatch '^[А-ЯЁ]') {
            $value = $value.Substring(0, 1).ToUpperInvariant() + $value.Substring(1)
        }
        return $value
    }
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $Token.ToCharArray()) {
        $lowerCh = $ch.ToString().ToLowerInvariant()
        if ($script:translitChars.ContainsKey($lowerCh)) {
            $value = [string]$script:translitChars[$lowerCh]
            if ($value.Length -gt 0) {
                if ($ch -cmatch '[А-ЯЁ]') {
                    $value = $value.Substring(0, 1).ToUpperInvariant() + $value.Substring(1)
                }
                [void]$sb.Append($value)
            }
        }
        else {
            [void]$sb.Append($ch)
        }
    }
    return $sb.ToString()
}

function Convert-CppIdentifiers {
    param([string]$Text)
    $protected = New-Object 'System.Collections.Generic.List[string]'
    $protectPattern = '(?s)("(?:\\.|[^"\\])*"|\''(?:\\.|[^''\\])*\''|//[^\r\n]*|/\*.*?\*/)'
    $masked = [regex]::Replace($Text, $protectPattern, [System.Text.RegularExpressions.MatchEvaluator]{
        param($m)
        $idx = $protected.Count
        $protected.Add($m.Value)
        return ('¤PROT' + $idx + '¤')
    })

    # «главная» уже переводится в main; страхуем голый main и опечатку Int.
    $sourceText = $masked
    $masked = [regex]::Replace($sourceText, '\bInt\b', 'int')
    $sourceText = $masked
    $masked = [regex]::Replace($sourceText, '\bmain\s*\(', [System.Text.RegularExpressions.MatchEvaluator]{
        param($m)
        $before = $sourceText.Substring(0, $m.Index)
        if ($before -match '(?:int|void|auto)\s+$') { return $m.Value }
        return 'int ' + $m.Value
    })

    $idPattern = '[\p{L}_][\p{L}\p{N}_]*(?:[ \t]+[\p{L}_][\p{L}\p{N}_]*)*'
    $masked = [regex]::Replace($masked, $idPattern, [System.Text.RegularExpressions.MatchEvaluator]{
        param($m)
        $found = $m.Value
        if ($found -notmatch '[\u0400-\u052F]') { return $found }
        if ($script:identifierNames.ContainsKey($found)) { return [string]$script:identifierNames[$found] }
        $parts = [regex]::Split($found, '([ \t]+)')
        $result = ''
        $i = 0
        while ($i -lt $parts.Count) {
            $part = $parts[$i]
            if ($part -match '^[ \t]+$' -or $part -notmatch '[\u0400-\u052F]') {
                $result += $part
                $i++
                continue
            }
            # Соседние русские слова — одно имя: ЖИзни игрока → Jizni_Player.
            $group = @($part)
            $j = $i + 1
            while ($j + 1 -lt $parts.Count -and
                   $parts[$j] -match '^[ \t]+$' -and
                   $parts[$j + 1] -match '[\u0400-\u052F]') {
                $group += $parts[$j + 1]
                $j += 2
            }
            if ($group.Count -eq 1) {
                $result += Convert-RusToken $group[0]
            }
            else {
                $phrase = $group -join ' '
                if ($script:identifierNames.ContainsKey($phrase)) {
                    $result += [string]$script:identifierNames[$phrase]
                }
                else {
                    $result += (($group | ForEach-Object { Convert-RusToken $_ }) -join '_')
                }
            }
            $i = $j
        }
        return $result
    })

    for ($i = 0; $i -lt $protected.Count; $i++) {
        $masked = $masked.Replace(('¤PROT' + $i + '¤'), $protected[$i])
    }
    return $masked
}

function New-AliasRegex {
    param($Map)
    $keys = @($Map.Keys | Sort-Object @{ Expression = { $_.Length } } -Descending)
    $parts = foreach ($k in $keys) {
        $words = $k -split '\s+'
        (($words | ForEach-Object { [regex]::Escape($_) }) -join '\s+')
    }
    $pattern = '(?<![\p{L}\p{N}_$])(?:' + ($parts -join '|') + ')(?![\p{L}\p{N}_$])'
    return [regex]::new($pattern, [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
}

function Get-LineNumber {
    param([string]$Text, [int]$Index)
    $before = $Text.Substring(0, [Math]::Min($Index, $Text.Length))
    return (1 + [regex]::Matches($before, "`n").Count)
}

function Restore-Tokens {
    param([string]$Text, [string]$Prefix, [System.Collections.Generic.List[string]]$Items)
    for ($i = 0; $i -lt $Items.Count; $i++) {
        $Text = $Text.Replace(($Prefix + $i + '¤'), $Items[$i])
    }
    return $Text
}

function Convert-Nos {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [int]$Depth = 0,
        [bool]$TopLevel = $true
    )

    $full = [System.IO.Path]::GetFullPath($Path)
    $label = if ($TopLevel) { '' } else { '[' + [System.IO.Path]::GetFileName($full) + '] ' }

    function LocalDiag {
        param(
            [string]$Level,
            [string]$Text = '',
            [string]$Category = '',
            [hashtable]$Tokens = @{}
        )
        if ($Category) {
            Add-Diag $Level ($label + '[' + $Category + '] ' + (Get-DiagText $Category $Tokens))
        }
        else {
            Add-Diag $Level ($label + $Text)
        }
    }

    if ($script:visited.ContainsKey($full)) {
        LocalDiag 'error' '[ОШИБКА] Файл уже подключён. Цикл подключений — это не мем, это баг.'
        return ''
    }
    if ($Depth -ge 16) {
        LocalDiag 'error' '[ОШИБКА] Слишком глубоко. Ностальгия не резиновая, 16 уровней — предел.'
        return ''
    }
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) {
        LocalDiag 'error' -Category 'Ошибка включения файла' -Tokens @{ файл = $full }
        return ''
    }
    $script:visited[$full] = $true

    $raw = [System.IO.File]::ReadAllText($full, [System.Text.Encoding]::UTF8)

    if ($raw.Trim().Length -eq 0) {
        LocalDiag 'error' -Category 'Пустой файл' -Tokens @{ файл = $full }
    }

    # Матрёшкин синдром: мат запрещён везде, код выхода 17654.
    if (Find-Mat $raw) {
        LocalDiag 'error' '17654 - МАТИРШИНИК!!!!!'
        $script:hasMat = $true
        return ''
    }

    # Главное правило вселенной.
    if ($raw.Contains('52')) {
        LocalDiag 'error' 'Ошибка52'
        $line52 = Get-LineNumber $raw $raw.IndexOf('52')
        LocalDiag 'info' "[ПОДСКАЗКА] Цифра 52 найдена в строке $line52. Она запрещена везде: в коде, в строках и в комментариях. 52 — это не число, это тревога."
    }

    # 13 запрещён как отдельное число. 1337 и 8008135 — старые мемы, их не трогаем.
    $match13 = [regex]::Match($raw, '(?<![\d])13(?![\d])')
    if ($match13.Success) {
        LocalDiag 'error' 'Ошибка13'
        $line13 = Get-LineNumber $raw $match13.Index
        LocalDiag 'info' "[ПОДСКАЗКА] Число 13 найдено в строке $line13. Оно плохое, убери его отовсюду."
        $script:has13 = $true
    }

    # Комментарии — защита от конца света.
    $commentPattern = '(?<memeblock>(?:мем_начало|кек_начало)[\s\S]*?(?:мем_конец|кек_конец))|(?<line>//[^\r\n]*)|(?<block>/\*[\s\S]*?\*/)|(?<memeline>(?:мем|кек|лол|прикол|анекдот|шутка|мемчик):[^\r\n]*)'
    $commentRegex = [regex]::new($commentPattern, [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
    $hasComments = $commentRegex.IsMatch($raw) -or $raw -match 'мем_начало|кек_начало'

    if ($hasComments -eq $false) {
        LocalDiag 'error' -Category 'Нет ни одного комментария' -Tokens @{ N = ($raw -split "`n").Count; файл = $full }
    }

    # 1) Директива 67: подключить библиотеку, хедер или другой .nos-файл.
    #    Директивы ищутся только с начала строки и вне комментариев —
    #    иначе упоминание 67 в меме превращалось бы в новое подключение.
    $includeRegex = [regex]::new(
        '^[ \t]*(67)\b(?:[ \t]+(?<angle><[^>\r\n]+>)|[ \t]+(?<quote>"[^"\r\n]+")|[ \t]+(?<bare>[A-Za-z0-9_./\\-]+))?',
        [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
    )
    $sb = [System.Text.StringBuilder]::new()
    $inBlockComment = $false
    foreach ($line in ($raw -split "`r?`n")) {
        $trim = $line.TrimStart()

        if ($inBlockComment) {
            [void]$sb.AppendLine($line)
            if ($trim -match '\*/|мем_конец|кек_конец') { $inBlockComment = $false }
            continue
        }
        if ($trim -match '^(?:/\*|мем_начало|кек_начало)') {
            if ($trim -notmatch '\*/|мем_конец|кек_конец') { $inBlockComment = $true }
            [void]$sb.AppendLine($line)
            continue
        }
        if ($trim -match '^(?://|мем:|кек:|лол:|прикол:|анекдот:|шутка:|мемчик:)') {
            [void]$sb.AppendLine($line)
            continue
        }

        $newLine = $includeRegex.Replace($line, [System.Text.RegularExpressions.MatchEvaluator]{
            param($m)
            $script:translated++

            if ($m.Groups['angle'].Success) { return '#include ' + $m.Groups['angle'].Value }
            if ($m.Groups['bare'].Success) { return '#include <' + $m.Groups['bare'].Value + '>' }

            if ($m.Groups['quote'].Success) {
                $arg = $m.Groups['quote'].Value.Trim('"')
                if ($arg -match '\.nos$') {
                    $incPath = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($full), $arg))
                    if (Test-Path -LiteralPath $incPath -PathType Leaf) {
                        $incCpp = Convert-Nos -Path $incPath -Depth ($Depth + 1) -TopLevel $false
                        return ("// --- подключено: " + $arg + " ---`r`n" + $incCpp + "// --- конец: " + $arg + " ---")
                    }
                    LocalDiag 'warn' -Category 'Ошибка включения файла' -Tokens @{ файл = $arg }
                }
                return '#include "' + $arg + '"'
            }

            return '#include <iostream>'
        })
        [void]$sb.AppendLine($newLine)
    }
    $work = $sb.ToString()

    # 2) Прячем строковые литералы.
    $literalPattern = '"(?:\\.|[^"\\])*"|''(?:\\.|[^''\\])*'''
    $literalRegex = [regex]::new($literalPattern, [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
    $work = $literalRegex.Replace($work, [System.Text.RegularExpressions.MatchEvaluator]{
        param($m)
        $idx = $script:literals.Count
        $script:literals.Add($m.Value)
        return ("¤LIT" + $idx + "¤")
    })

    # 3) Прячем комментарии и переводим мемные комментарии в C++-ные.
    $work = $commentRegex.Replace($work, [System.Text.RegularExpressions.MatchEvaluator]{
        param($m)
        if ($m.Groups['line'].Success -or $m.Groups['block'].Success) {
            $value = $m.Value
        }
        elseif ($m.Groups['memeline'].Success) {
            $colon = $m.Value.IndexOf(':')
            $value = '//' + $m.Value.Substring($colon + 1)
        }
        else {
            $inner = $m.Value -replace '^(?:мем_начало|кек_начало)', ''
            $inner = $inner -replace '(?:мем_конец|кек_конец)$', ''
            $value = '/*' + $inner + '*/'
        }
        $idx = $script:comments.Count
        $script:comments.Add($value)
        return ("¤CMT" + $idx + "¤")
    })

    # 3.4) Вежливость: команда «пж».
    #      Каждые 5 строк кода должна быть хотя бы одна «пж».
    #      Слишком много «пж» — тоже плохо.
    $pzhCount = 0
    $codeLineCount = 0
    $inBlockCommentPzh = $false
    foreach ($rawLine in ($raw -split "`r?`n")) {
        $rt = $rawLine.Trim()
        if ($inBlockCommentPzh) {
            if ($rt -match '\*/|мем_конец|кек_конец') { $inBlockCommentPzh = $false }
            continue
        }
        if ($rt -match '^(?:/\*|мем_начало|кек_начало)') {
            if ($rt -notmatch '\*/|мем_конец|кек_конец') { $inBlockCommentPzh = $true }
            continue
        }
        if ($rt -match '^(?://|мем:|кек:|лол:|прикол:|анекдот:|шутка:|мемчик:)') { continue }
        if ($rt -match '^(?i:пж)[\.;!]*$') {
            $pzhCount++
            continue
        }
        $rtClean = $literalRegex.Replace($rt, '')
        if ($rtClean.Trim().Length -gt 0 -and $rtClean.Trim() -notmatch '^[\{\}\(\);,\[\]]+$') {
            $codeLineCount++
        }
    }

    $pzhLines = [System.Collections.Generic.List[string]]::new()
    foreach ($wl in ($work -split "`r?`n")) {
        if ($wl.Trim() -match '^(?i:пж)[\.;!]*$') { $pzhLines.Add(''); continue }
        $pzhLines.Add($wl)
    }
    $work = ($pzhLines.ToArray() -join "`r`n")

    $pzhRequired = [int][math]::Floor($codeLineCount / 5)
    if ($codeLineCount -ge 5 -and $pzhCount -lt $pzhRequired) {
        LocalDiag 'error' -Category 'Недостаточно вежливо' -Tokens @{ нужно = $pzhRequired; есть = $pzhCount; строк = $codeLineCount }
    }
    $pzhTooMany = [int][math]::Ceiling($codeLineCount / 3)
    if ($pzhCount -gt 0 -and $pzhCount -gt $pzhRequired -and $pzhCount -gt $pzhTooMany) {
        LocalDiag 'error' 'Подлиза!!!!! ЗАпретить!!!'
    }

    # 3.5) Ни одной английской команды! Смотрим на ОРИГИНАЛ: в $work уже
    #      лежат переведённые подключения с их int/return — на них не ругаемся.
    $englishKeywordPattern = '(?<![A-Za-z_])(?:if|else|for|while|do|switch|case|default|break|continue|return|goto|int|double|float|char|bool|void|auto|long|short|unsigned|const|static|class|struct|public|private|protected|namespace|using|template|try|catch|throw|new|delete|this|true|false|nullptr|cout|cin|endl|main|sizeof|operator)(?![A-Za-z_])'
    $inBlockComment = $false
    foreach ($srcLine in ($raw -split "`r?`n")) {
        $trimmed = $srcLine.TrimStart()
        if ($inBlockComment) {
            if ($trimmed -match '\*/|мем_конец|кек_конец') { $inBlockComment = $false }
            continue
        }
        if ($trimmed -match '^(?:/\*|мем_начало|кек_начало)') {
            if ($trimmed -notmatch '\*/|мем_конец|кек_конец') { $inBlockComment = $true }
            continue
        }
        if ($trimmed -match '^(?://|мем:|кек:|лол:|прикол:|анекдот:|шутка:|мемчик:)') { continue }
        $codeOnly = $literalRegex.Replace($srcLine, '')
        $engMatch = [regex]::Match($codeOnly, $englishKeywordPattern)
        if ($engMatch.Success) {
            LocalDiag 'warn' -Category 'Английская команда' -Tokens @{ код = $engMatch.Value }
            break
        }
    }

    # 3.55) Запрещённые конструкции. Скретч-детектор.
    #       Не трогаем строки, комментарии и строки-директивы 67/#include:
    #       там символы < > — часть синтаксиса подключения, а не сравнение.
    $forbiddenWordPattern = '(?<![\p{L}\p{N}_$])(?:если|повторять)(?![\p{L}\p{N}_$])'
    $forbiddenOpPattern = '(?:==|!=|<=|>=)|(?<![<>=!\-])<(?![<])|(?<![<>=!\-])>(?![>])'
    $forbiddenHere = $false
    $inBlockComment = $false
    foreach ($srcLine in ($raw -split "`r?`n")) {
        $trimmed = $srcLine.TrimStart()
        if ($inBlockComment) {
            if ($trimmed -match '\*/|мем_конец|кек_конец') { $inBlockComment = $false }
            continue
        }
        if ($trimmed -match '^(?:/\*|мем_начало|кек_начало)') {
            if ($trimmed -notmatch '\*/|мем_конец|кек_конец') { $inBlockComment = $true }
            continue
        }
        if ($trimmed -match '^(?://|мем:|кек:|лол:|прикол:|анекдот:|шутка:|мемчик:|#|67\b)') { continue }
        $codeOnly = $literalRegex.Replace($srcLine, '')
        if ($codeOnly -match $forbiddenWordPattern -or $codeOnly -match $forbiddenOpPattern) {
            LocalDiag 'error' 'ДЛя того что-бы использовать эти слова пойди и поиграй в скретче)'
            $script:hasForbidden = $true
            $forbiddenHere = $true
            break
        }
    }

    if ($forbiddenHere) { return '' }

    # 3.6) Натыкано(Клавиша) — нажата клавиша, положить её в переменную.
    #      Натыкано() без аргумента остаётся простым kbhit().
    $natyPattern = '(?<![\p{L}\p{N}_$])Натыкано\s*\(\s*([\p{L}_][\p{L}\p{N}_]*)\s*\)'
    $work = [regex]::Replace($work, $natyPattern, '(kbhit() ? ($1 = getch(), 1) : 0)')

    # 4) Заменяем мемы на C++.
    $windowKeys = @(
        'Окошко', 'ЗакрытьОкно', 'Красить', 'Залить', 'Заполнить', 'Шар',
        'Черта', 'Надпись', 'Показать', 'Живо', 'Нажата', 'СоздамХомяка',
        'НарисуюХомяков', 'ХомякНажат', 'Сон', 'ВТекст',
        'стрелка_вверх', 'стрелка_вниз', 'стрелка_влево', 'стрелка_вправо',
        'эскейп', 'пробел', 'красный', 'зелёный', 'зеленый', 'синий', 'голубой',
        'белый', 'чёрный', 'черный', 'жёлтый', 'желтый', 'серый', 'оранжевый',
        'фиолетовый', 'розовый', 'коричневый', 'бирюзовый'
    )
    $aliasRegex = New-AliasRegex $map
    $work = $aliasRegex.Replace($work, [System.Text.RegularExpressions.MatchEvaluator]{
        param($m)
        $key = $m.Value -replace '\s+', ' '
        if ($map.Contains($key)) {
            $script:translated++
            if ($key -eq 'Я художник') { $script:needsArtist = $true }
            if ($windowKeys -contains $key) { $script:needsWindow = $true }
            if ($key -eq 'Пауза' -or $key -eq 'Жди' -or $key -eq 'Ждать') { $script:needsPause = $true }
            return [string]$map[$key]
        }
        return $m.Value
    })

    # 5) Убираем лишние пробелы от пустых мемов вроде «нян кот».
    $cpp = [regex]::Replace($work, '(?<=\S)[ \t]{2,}', ' ')

    # 6) Проверки.
    $open = ([regex]::Matches($cpp, '\{')).Count
    $close = ([regex]::Matches($cpp, '\}')).Count
    if ($open -gt $close) {
        LocalDiag 'error' -Category 'Не закрыта {'
    }
    elseif ($close -gt $open) {
        LocalDiag 'error' -Category 'Лишняя }'
    }

    if ($TopLevel -and $cpp -notmatch '\bmain\s*\(') {
        LocalDiag 'warn' -Category 'Нет точки входа'
    }

    if ($cpp -match '\bcout\b' -and $cpp -notmatch '#include') {
        LocalDiag 'warn' -Category 'Необъявленная переменная' -Tokens @{ имя = 'cout' }
    }

    if ($script:translated -eq 0 -and $raw.Trim().Length -gt 0) {
        LocalDiag 'warn' '[ВНИМАНИЕ] Ни одного мема не переведено. Код слишком серьёзный. Ностальгия одобряет только мемы и ламповый шум.'
    }

    if ($Strict) {
        $unknown = [regex]::Matches($cpp, '[\u0400-\u04FF\u0500-\u052F][\u0400-\u04FF\u0500-\u052F0-9_]*') |
            ForEach-Object { $_.Value } | Sort-Object -Unique
        foreach ($word in $unknown) {
            LocalDiag 'warn' "[ВНИМАНИЕ] Слово «$word» не найдено в словаре мемов. Возможно, это новый мем — тогда добавь его в Get-MemeMap."
        }
    }

    $semiLines = $cpp -split "`r?`n"
    $blockStarters = '^(?:if|else|for|while|do|try|catch|switch|case|default|public:|private:|protected:|class|struct|namespace|template)\b'
    for ($lineIdx = 0; $lineIdx -lt $semiLines.Count; $lineIdx++) {
        $t = $semiLines[$lineIdx].Trim()
        if ($t.Length -gt 2 -and
            $t -notmatch '[;{}:,]$' -and
            -not $t.StartsWith('#') -and
            -not $t.StartsWith('//') -and
            -not $t.StartsWith('/*') -and
            -not $t.StartsWith('¤') -and
            $t -notmatch $blockStarters -and
            $t -notmatch '\($' -and
            $t -notmatch '\\$') {
            LocalDiag 'warn' -Category 'Пропущена ;' -Tokens @{ строка = ($lineIdx + 1); код = $t }
        }
    }

    # 7) Дополнительные проверки: переменные, функции, типы, стиль.
    Invoke-ExtraChecks -Raw $raw -Cpp $cpp -Literals $script:literals -Path $full -TopLevel $TopLevel -Report {
        param($Level, $Category, $Tokens)
        LocalDiag $Level -Category $Category -Tokens $Tokens
    }

    # 8) Возвращаем литералы и комментарии на места.
    # Сначала комментарии: внутри них могут остаться плейсхолдеры строк
    # (например, упоминание 67 "utils.nos" в меме).
    $cpp = Restore-Tokens $cpp '¤CMT' $script:comments
    $cpp = Restore-Tokens $cpp '¤LIT' $script:literals

    return $cpp
}

function Invoke-ExtraChecks {
    param(
        [string]$Raw,
        [string]$Cpp,
        [System.Collections.Generic.List[string]]$Literals,
        [string]$Path,
        [bool]$TopLevel,
        [scriptblock]$Report
    )

    $emitted = @{}
    function Once {
        param([string]$Level, [string]$Category, [hashtable]$Tokens = @{})
        if ($emitted.ContainsKey($Category)) { return }
        $emitted[$Category] = $true
        & $Report $Level $Category $Tokens
    }

    try {
        $known = @('int','double','float','char','bool','string','void','auto','long','short','unsigned','const','static',
                   'class','struct','public','private','protected','namespace','using','template','typename','try','catch',
                   'throw','new','delete','return','if','else','for','while','do','break','continue','switch','case','default',
                   'sizeof','this','operator','true','false','nullptr','NULL','cout','cin','endl','std','main','printf',
                   'getline','vector','map','set','queue','stack','pair','sort','find','sqrt','pow','abs','max','min',
                    'srand','rand','time','clock','exit','malloc','free','strlen','strcpy','strcmp','sprintf','snprintf',
                    'memset','memcpy','qsort','toupper','tolower','isdigit','isalpha',
                    'Sleep','GetAsyncKeyState','GetStdHandle','SetConsoleOutputCP','SetConsoleCP','GetConsoleMode',
                    'SetConsoleCursorPosition','CreateSolidBrush','DeleteObject','FillRect','FrameRect',
                    'GetTickCount','MessageBox','CreateWindowEx','RegisterClass','GetMessage','DispatchMessage')

        $typePattern = '(?:int|double|float|char|bool|string|void|auto|long|short|unsigned|const|static|std::vector|std::map|std::set|std::pair)'
        # Имя не может быть ещё одним типом/модификатором: иначе «const int В»
        # разбирается как объявление с именем «int», и компилятор ругается сам на себя.
        $notAType = '(?!(?:const|static|unsigned|signed|long|short|volatile|mutable|register|inline|constexpr|explicit|virtual|friend|typedef|struct|class|enum|union|namespace|using|template|typename|int|double|float|char|bool|string|void|auto|size_t|wchar_t)\b)'
        $declRegex = [regex]('(?<![\w:])' + $typePattern + '\s+' + $notAType + '([А-Яа-яЁёA-Za-z_][А-Яа-яЁёA-Za-z0-9_]*)')
        $funcRegex = [regex]('(?<![\w:])' + $typePattern + '\s+([А-Яа-яЁёA-Za-z_][А-Яа-яЁёA-Za-z0-9_]*)\s*\(([^)]*)\)\s*\{')

        $declNames = @()
        foreach ($m in $declRegex.Matches($Cpp)) { $declNames += $m.Groups[1].Value }

        # Имена после запятой — тоже объявления: «int a, b = 2, c[10];».
        # Без этого компилятор ругался на b и c, хотя они объявлены.
        $declStmtRegex = [regex]('(?m)^[ \t]*(?:(?:const|static|unsigned|signed|volatile|constexpr|long|short)\s+)*(?:int|double|float|char|bool|string|auto|std::vector|std::map|std::set|std::pair)\b[^;\r\n]*')
        $typeWords = @('const','static','unsigned','signed','volatile','constexpr','long','short','int','double','float','char','bool','string','void','auto','std','vector','map','set','pair')
        foreach ($stmt in $declStmtRegex.Matches($Cpp)) {
            $text = [regex]::Replace($stmt.Value, '=[^,;\r\n]*', '=')
            foreach ($id in [regex]::Matches($text, '([А-Яа-яЁёA-Za-z_][А-Яа-яЁёA-Za-z0-9_]*)')) {
                $n = $id.Groups[1].Value
                if ($typeWords -contains $n) { continue }
                $declNames += $n
            }
        }
        $declNames = @($declNames | Sort-Object -Unique)

        $funcNames = @()
        $paramNames = @()
        $funcParamCounts = @{}
        $funcReturnTypes = @{}
        foreach ($m in $funcRegex.Matches($Cpp)) {
            $fname = $m.Groups[1].Value
            $funcNames += $fname
            $params = $m.Groups[2].Value
            $paramCount = 0
            if ($params.Trim().Length -gt 0) {
                $items = $params -split ','
                $paramCount = $items.Count
                $pnames = @()
                foreach ($item in $items) {
                    $words = $item.Trim() -split '\s+'
                    if ($words.Count -gt 0) { $pnames += $words[-1] }
                }
                if (@($pnames | Sort-Object -Unique).Count -lt $pnames.Count) {
                    Once 'warn' 'Дубликат параметра' @{ имя = $fname }
                }
                $paramNames += $pnames
            }
            $funcParamCounts[$fname] = $paramCount
            $typeWord = ($m.Value -split '\s+')[0]
            $funcReturnTypes[$fname] = $typeWord

            if ($paramCount -gt 5) { Once 'warn' 'Слишком много параметров' @{ имя = $fname; N = $paramCount } }

            # Тело функции: от открывающей до закрывающей скобки.
            $start = $m.Index + $m.Length - 1
            $depth = 0
            $end = -1
            for ($i = $start; $i -lt $Cpp.Length; $i++) {
                if ($Cpp[$i] -eq '{') { $depth++ }
                elseif ($Cpp[$i] -eq '}') {
                    $depth--
                    if ($depth -eq 0) { $end = $i; break }
                }
            }
            if ($end -gt $start) {
                $body = $Cpp.Substring($start + 1, $end - $start - 1)
                if ($body.Trim().Length -eq 0) { Once 'warn' 'Пустая функция' @{ имя = $fname } }
                if ($typeWord -ne 'void' -and $body -notmatch '\breturn\b') {
                    Once 'warn' 'Функция не возвращает значение' @{ имя = $fname; тип1 = $typeWord }
                }
                if ($body -match ('(?<![\w])' + [regex]::Escape($fname) + '\s*\(') -and $body -notmatch '\bif\b') {
                    Once 'warn' 'Рекурсия без выхода' @{ имя = $fname }
                }
            }
        }
        $funcNames = @($funcNames | Sort-Object -Unique)
        if (@($funcNames).Count -lt @($funcRegex.Matches($Cpp) | ForEach-Object { $_.Groups[1].Value }).Count) {
            Once 'warn' 'Дубликат функции' @{ имя = ($funcNames | Select-Object -First 1) }
        }

        # Вызовы функций.
        $callRegex = [regex]'(?<![\w.])([А-Яа-яЁёA-Za-z_]\w*)\s*\(([^)]*)\)'
        foreach ($m in $callRegex.Matches($Cpp)) {
            $name = $m.Groups[1].Value
            if ($known -contains $name -or $funcNames -contains $name -or $name -like 'нс_*') { continue }
            $prev = if ($m.Index -gt 0) { $Cpp[$m.Index - 1] } else { ' ' }
            if ($prev -match '[\w.]') { continue }
            Once 'warn' 'Необъявленная функция' @{ имя = $name }
            break
        }

        # Необъявленные переменные (только кириллические имена, чтобы не ловить C++).
        $identRegex = [regex]'(?<![\w.])([\u0400-\u04FF\u0500-\u052F][\u0400-\u04FF\u0500-\u052FA-Za-z0-9_]*)(?![\w])'
        $unknownVars = @()
        foreach ($m in $identRegex.Matches($Cpp)) {
            $name = $m.Groups[1].Value
            $follow = if ($m.Index + $m.Length -lt $Cpp.Length) { $Cpp[$m.Index + $m.Length] } else { ' ' }
            if ($declNames -contains $name -or $funcNames -contains $name -or $known -contains $name) { continue }
            if ($follow -eq '(') { continue }
            $unknownVars += $name
        }
        $unknownVars = @($unknownVars | Sort-Object -Unique)
        if ($unknownVars.Count -gt 0) {
            Once 'warn' 'Необъявленная переменная' @{ имя = $unknownVars[0] }
        }

        # Повторные объявления, неиспользуемые и неинициализированные переменные.
        $seenDecl = @{}
        foreach ($m in $declRegex.Matches($Cpp)) {
            $name = $m.Groups[1].Value
            if ($funcNames -contains $name) { continue }
            if ($seenDecl.ContainsKey($name)) {
                Once 'warn' 'Повторное объявление' @{ имя = $name }
            }
            $seenDecl[$name] = $true

            $count = ([regex]::Matches($Cpp, '(?<![\w.])' + [regex]::Escape($name) + '(?![\w])')).Count
            if ($count -le 1) {
                Once 'warn' 'Неиспользуемая переменная' @{ имя = $name }
            }
            elseif ($paramNames -notcontains $name) {
                # $m.Value — это только "тип имя", в нём никогда нет '='.
                # Смотрим на всю строку объявления, иначе ругаемся без причины.
                $lineStart = $Cpp.LastIndexOf("`n", $m.Index)
                if ($lineStart -lt 0) { $lineStart = 0 } else { $lineStart++ }
                $lineEnd = $Cpp.IndexOf("`n", $m.Index)
                if ($lineEnd -lt 0) { $lineEnd = $Cpp.Length }
                $declLine = $Cpp.Substring($lineStart, $lineEnd - $lineStart)
                if ($declLine -notmatch ('(?<![\w.])' + [regex]::Escape($name) + '\s*=') -and
                    $declLine -notmatch ('(?<![\w.])' + [regex]::Escape($name) + '\s*\[')) {
                    Once 'warn' 'Неинициализированная переменная' @{ имя = $name }
                }
            }
            if ($name.Length -gt 30) { Once 'warn' 'Имя слишком длинное' @{ имя = $name } }
        }

        # Числа, деление, странные символы.
        $big = [regex]::Match($Cpp, '\b\d{10,}\b')
        if ($big.Success) { Once 'warn' 'Слишком большое число' @{ код = $big.Value; тип1 = 'int' } }
        if ($Cpp -match '/\s*0(?!\d)') { Once 'error' 'Деление на ноль' @{ код = $Matches[0].Trim() } }
        $weird = [regex]::Match($Cpp, '[@`§±№€£¥≈≠≤≥∞]')
        if ($weird.Success) { Once 'warn' 'Неизвестный символ' @{ код = $weird.Value } }
        $weirdOp = [regex]::Match($Cpp, '[≈≠≤≥∞]')
        if ($weirdOp.Success) { Once 'warn' 'Неправильный оператор' @{ код = $weirdOp.Value } }
        $badName = [regex]::Match($Cpp, '\b\d+[А-Яа-яЁёA-Za-z_]\w*')
        if ($badName.Success) { Once 'warn' 'Неверное имя' @{ имя = $badName.Value } }

        # Строковые литералы.
        foreach ($lit in $Literals) {
            if ($lit.Length -gt 104) { Once 'warn' 'Слишком длинная строка' @{ N = $lit.Length; строка = 1 } }
            if ($lit -eq '""' -or $lit -eq "''") { Once 'warn' 'Пустая строка' @{} }
            $esc = [regex]::Match($lit, '\\(?!["''\\0abfnrtv])')
            if ($esc.Success) { Once 'warn' 'Неверная escape-последовательность' @{ код = $esc.Value } }
        }

        # Незакрытые конструкции в исходнике.
        foreach ($line in ($Raw -split "`r?`n")) {
            $quotes = ([regex]::Matches($line, '(?<!\\)"')).Count
            if ($quotes % 2 -ne 0) { Once 'error' 'Не закрыта "' @{}; break }
        }
        if (($Raw -match '/\*' -and $Raw -notmatch '\*/') -or ($Raw -match 'мем_начало' -and $Raw -notmatch 'мем_конец')) {
            Once 'error' 'Не закрыт комментарий' @{}
        }
        $parOpen = ([regex]::Matches($Cpp, '\(')).Count
        $parClose = ([regex]::Matches($Cpp, '\)')).Count
        if ($parOpen -gt $parClose) { Once 'error' 'Не закрыта (' @{} }
        elseif ($parClose -gt $parOpen) { Once 'error' 'Лишняя )' @{} }

        # Условия и циклы.
        if ($Cpp -match '\bif(?!\s*\()') { Once 'error' 'Ошибка в если' @{} }
        if ($Cpp -match '\bwhile(?!\s*\()') { Once 'error' 'Ошибка в пока' @{} }
        foreach ($m in [regex]::Matches($Cpp, '\bfor\s*\(([^)]*)\)')) {
            if (([regex]::Matches($m.Groups[1].Value, ';')).Count -lt 2) { Once 'error' 'Ошибка в для' @{} }
        }
        if ($Cpp -match '\breturn\s*;') { Once 'error' 'Ошибка в вернуть' @{} }
        if ($Cpp -match '\belse\b' -and $Cpp -notmatch '\bif\b') { Once 'error' 'Неверное ветвление' @{} }
        if ($Cpp -match '\bwhile\s*\(\s*true\s*\)') { Once 'warn' 'Бесконечный цикл' @{} }
        $constCond = [regex]::Match($Cpp, '\bif\s*\(\s*(true|false)\s*\)')
        if ($constCond.Success) { Once 'warn' 'Неиспользуемое условие' @{ код = $constCond.Groups[1].Value } }
        foreach ($m in [regex]::Matches($Cpp, '\b(?:if|while)\s*\(([^)]*)\)')) {
            if ($m.Groups[1].Value.Length -gt 60) { Once 'warn' 'Слишком сложное условие' @{ код = $m.Groups[1].Value.Substring(0, 40) }; break }
        }
        if ($Cpp -match '\b(?:while|for|if)\s*\([^)]*\)\s*\{\s*\}') { Once 'warn' 'Цикл без тела' @{} }

        # Стиль и импорты.
        $lines = @($Raw -split "`r?`n")
        if ($lines.Count -lt 10) { Once 'warn' 'Меньше 10 строк кода' @{ N = $lines.Count } }
        if ($lines.Count -gt 500) { Once 'warn' 'Слишком длинный файл' @{ файл = $Path; N = $lines.Count } }
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i].Length -gt 120) { Once 'warn' 'Слишком длинная строка' @{ строка = ($i + 1); N = 120 }; break }
        }
        $depth = 0; $maxDepth = 0
        foreach ($ch in $Cpp.ToCharArray()) {
            if ($ch -eq '{') { $depth++; if ($depth -gt $maxDepth) { $maxDepth = $depth } }
            elseif ($ch -eq '}') { $depth-- }
        }
        if ($maxDepth -gt 5) { Once 'warn' 'Слишком много вложенности' @{ N = $maxDepth } }

        $includes = @()
        foreach ($m in [regex]::Matches($Cpp, '#include\s+[<"]([^>"]+)[>"]')) { $includes += $m.Groups[1].Value }
        $dup = @($includes | Group-Object | Where-Object { $_.Count -gt 1 } | Select-Object -First 1)
        if ($dup.Count -gt 0) { Once 'warn' 'Дублирующийся импорт' @{ имя = $dup[0].Name } }
        $usageMap = @{
            'iostream' = 'cout|cin|endl'
            'vector'   = 'vector'
            'string'   = 'string'
            'algorithm'= 'sort|find'
            'cmath'    = 'sqrt|pow|abs'
            'map'      = 'map'
            'set'      = 'set'
            'queue'    = 'queue'
            'stack'    = 'stack'
        }
        foreach ($inc in ($includes | Sort-Object -Unique)) {
            $short = $inc -replace '^.*[/\\]', ''
            if ($usageMap.ContainsKey($short) -and $Cpp -notmatch ('\b(?:' + $usageMap[$short] + ')\b')) {
                Once 'warn' 'Неиспользуемый импорт' @{ имя = $short }
            }
        }
    }
    catch {
        & $Report 'error' 'Внутренняя ошибка компилятора' @{ код = $_.Exception.Message }
    }
}

# ----------------------------------------------------------------.main

$map = Get-MemeMap

# ----------------------------------------------------------------.menu-команды

$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path

if ($Idiot) {
    $phrases = @(
        'ДА ну правда?',
        'Поздравляю.',
        'Ну ты и гений, конечно.',
        'Скретч по тебе плачет.',
        'Ладно, допустим.',
        'Компилятор поверил. Я — нет.',
        'Ты уверен? Ну ладно.'
    )
    Write-Host ($phrases | Get-Random)
    exit 0
}

if ($Rules) {
    Write-Host $script:BANNER
    Write-Host ''
    Write-Host 'ПРАВИЛА НОСТАЛЬГИИ:'
    Write-Host ''
    Write-Host '  1. Файлы только .nos. Компилятор сразу делает .exe и удаляет временный .cpp.'
    Write-Host '  2. Каждый файл начинается с директивы 67 (подключение).'
    Write-Host '  3. Пиши мемами, а не английскими командами.'
    Write-Host '     Английское слово — предупреждение [Английская команда].'
    Write-Host '  4. Запрещённые конструкции: если, повторять, ==, <=, >=, >, <, !=.'
    Write-Host '     На них компилятор отвечает:'
    Write-Host '     ДЛя того что-бы использовать эти слова пойди и поиграй в скретче)'
    Write-Host '     Сравнивай мемами: близнец, неть, выше, ниже, старшийбрат, младшийбрат.'
    Write-Host '  5. Число 52 запрещено везде. Это Ошибка52, код выхода 52.'
    Write-Host '  6. Отдельное число 13 запрещено. Это Ошибка13, код выхода 13.'
    Write-Host '  7. Мат запрещён. Это 17654 - МАТИРШИНИК!!!!! и код выхода 17654.'
    Write-Host '  8. Комментарии — это мем:, кек:, лол:, прикол:, анекдот:, шутка:, мемчик:.'
    Write-Host '  9. Если есть ошибки, файл .cpp НЕ создаётся. Совсем.'
    Write-Host ' 10. Хотя бы один мем-комментарий обязателен. Без него — ошибка и никакой сборки.'
    Write-Host ' 11. Собранный .exe сам включает UTF-8 в консоли, кириллица не ломается.'
    Write-Host ' 12. Вежливость обязательна: команда «пж» должна стоять хотя бы раз на каждые 5 строк кода.'
    Write-Host '     Мало «пж» — «Недостаточно вежливо». Слишком много — «Подлиза!!!!! ЗАпретить!!!»'
    Write-Host ''
    exit 0
}

if ($Help) {
    $helpText = @'
НОСТАЛЬГИЯ — команды и что они значат
=====================================

МЕНЮ nostalgia.cmd (выбирается цифрами 1-5):
  1  .nos >> .exe   перевести, собрать и удалить временный .cpp
  2  help           показать этот список и создать .txt с командами
  3  rules          объяснить правила языка НОСТАЛЬГИЯ
  4  i_am_an_ideot  компилятор скажет что-нибудь обидное и смешное
  5  quit           выйти

КОМАНДНАЯ СТРОКА:
  nostalgia.cmd файл.nos             сделать файл.exe (cpp удалить)
  nostalgia.cmd файл.nos -Out x.cpp  собрать из конкретного временного .cpp
  nostalgia.cmd файл.nos -Check      только проверить, файлы не писать
  nostalgia.cmd файл.nos -KeepCpp    оставить .cpp после сборки
  nostalgia.cmd файл.nos -Run        собрать .exe и сразу запустить
  nostalgia.cmd -Memes               показать весь словарь мемов
  nostalgia.cmd -Help                этот список
  nostalgia.cmd -Rules               правила языка
  nostalgia.cmd -Idiot               шутка компилятора

СБОРКА:
  Автоматически: .nos -> .cpp -> .exe, затем .cpp удаляется.
  build-mingw.cmd больше не нужен — сборка встроена в nostalgia.cmd.

ПОДКЛЮЧЕНИЯ:
  67                     #include <iostream>
  67 <vector>            #include <vector>
  67 vector              #include <vector>
  67 "local.h"           #include "local.h"
  67 "utils.nos"         перевести utils.nos и вставить результат

ОСНОВНЫЕ МЕМЫ:
  древний оракул         if
  отнюдь                 else
  булочкассосиской       while
  чайбутерброд           for
  верни                  return
  печать                 cout
  конец_строки           endl
  нян кот                (убрать)
  плохо                  int
  строка                 string
  константа              const
  близнец                ==
  неть                   !=
  выше                   >
  ниже                   <
  старшийбрат            >=
  младшийбрат            <=

КОНСОЛЬ:
  Пауза;                 ждать нажатия любой клавиши и не закрывать окно
  Натыкано(клавиша)      проверить/прочитать нажатую клавишу

ОКНА WIN32:
  Окошко("Заголовок", ш, в)   создать окно
  Живо()                      качать события, пока окно открыто
  Красить(цвет)               выбрать цвет
  Залить()                    залить фон
  Заполнить(x1, y1, x2, y2)   прямоугольник
  Шар(x, y, r)                круг
  Черта(x1, y1, x2, y2)       линия
  Надпись("текст", x, y, р)   текст
  Нажата(клавиша)             проверка клавиши
  СоздамХомяка(x, y, ш, в, "Текст")  создать кнопку-хомяка, вернуть номер
  НарисуюХомяков()            нарисовать все кнопки-хомяки
  ХомякНажат(номер)           true, если по хомяку кликнули
  Показать()                  показать кадр
  Сон(мс)                     пауза
  ЗакрытьОкно()               закрыть окно

ЦВЕТА:
  красный, зелёный, синий, голубой, белый, чёрный, жёлтый,
  серый, оранжевый, фиолетовый, розовый, коричневый, бирюзовый

ЗАПРЕЩЕНО:
  если, повторять, ==, <=, >=, >, <, !=
  Компилятор скажет:
  ДЛя того что-бы использовать эти слова пойди и поиграй в скретче)

  Число 52  -> Ошибка52, код выхода 52
  Число 13  -> Ошибка13, код выхода 13
  Мат       -> 17654 - МАТИРШИНИК!!!!! , код выхода 17654
'@
    $helpPath = Join-Path $projectRoot 'НОСТАЛЬГИЯ-команды.txt'
    try {
        [System.IO.File]::WriteAllText($helpPath, $helpText + "`r`n", (New-Object System.Text.UTF8Encoding($true)))
        Write-Host $helpText
        Write-Host ''
        Write-Host ("Файл с командами: " + $helpPath)
    }
    catch {
        Write-Host $helpText
        Write-Host ''
        Write-Host ('[Ошибка записи файла] ' + $helpPath)
        exit 1
    }
    exit 0
}

if ($Memes) {
    Show-Memes $map
    exit 0
}

if (-not $Source) {
    Write-Host $script:BANNER
    Write-Host ''
    Write-Host 'Использование:'
    Write-Host '  nostalgia.cmd файл.nos            сделать файл.exe (cpp удалить)'
    Write-Host '  nostalgia.cmd файл.nos -Out x.cpp собрать из конкретного временного .cpp'
    Write-Host '  nostalgia.cmd файл.nos -Check     только проверить, файлы не писать'
    Write-Host '  nostalgia.cmd файл.nos -KeepCpp   оставить .cpp после сборки'
    Write-Host '  nostalgia.cmd файл.nos -Run       собрать .exe и сразу запустить (нужен g++)'
    Write-Host '  nostalgia.cmd -Memes              показать весь словарь мемов'
    Write-Host '  nostalgia.cmd файл.nos -Strict    ещё и ругаться на незнакомые русские слова'
    Write-Host ''
    Write-Host 'Подключения: 67, 67 <vector>, 67 vector, 67 "local.h", 67 "utils.nos"'
    exit 1
}

if (-not (Test-Path -LiteralPath $Source -PathType Leaf)) {
    Write-Host ('[' + 'Ошибка включения файла' + '] ' + (Get-DiagText 'Ошибка включения файла' @{ файл = $Source }))
    exit 1
}

try {
    $sourceFull = (Resolve-Path -LiteralPath $Source).Path
    $cpp = Convert-Nos -Path $sourceFull -TopLevel $true
}
catch {
    Add-CatDiag 'error' 'Внутренняя ошибка компилятора' @{ код = $_.Exception.Message }
    Write-Host ('[Внутренняя ошибка компилятора] ' + (Get-DiagText 'Внутренняя ошибка компилятора' @{ код = $_.Exception.Message }))
    exit 1
}

$errorCount = @($script:diags | Where-Object { $_.Level -eq 'error' }).Count
if ($errorCount -gt 10) {
    Add-CatDiag 'warn' 'Слишком много ошибок' @{ N = $errorCount }
}

$header = '// Сгенерировано компилятором НОСТАЛЬГИЯ. Не трогай руками, оно живое.' + "`r`n"

$prefix = $header + '#include "nostalgia.h"' + "`r`n"

$cpp = $prefix + $cpp
# Имена переменных и хелперов — только латиницей, строки и комментарии остаются.
$cpp = Convert-CppIdentifiers $cpp

if (-not $cpp.EndsWith("`n")) { $cpp += "`r`n" }

if (-not $Quiet) {
    Write-Host $script:BANNER
    Write-Host "Файл: $Source"
    Write-Host "Переведено мемов: $script:translated"
    Write-Host ''
    Write-Host 'ДИАГНОСТИКА:'
    if ($script:diags.Count -eq 0) {
        Write-Host ('  ' + (Get-DiagText 'Нет ошибок'))
    }
    else {
        $ordered = @($script:diags | Sort-Object @{ Expression = { switch ($_.Level) { 'error' { 0 } 'warn' { 1 } default { 2 } } } })
        foreach ($d in $ordered) { Write-Host ('  ' + $d.Text) }
    }
    Write-Host ''
}

$hasErrors = @($script:diags | Where-Object { $_.Level -eq 'error' }).Count -gt 0
$has52 = @($script:diags | Where-Object { $_.Text -eq 'Ошибка52' }).Count -gt 0
$has13 = @($script:diags | Where-Object { $_.Text -eq 'Ошибка13' }).Count -gt 0
$hasMat = @($script:diags | Where-Object { $_.Text -eq '17654 - МАТИРШИНИК!!!!!' }).Count -gt 0

if ($hasErrors) {
    if (-not $Quiet) {
        Write-Host 'Компиляция прервана. Исправь ошибки и попробуй снова, как в 2007-м.'
    }
    if ($hasMat) { exit 17654 }
    if ($has52) { exit 52 }
    if ($has13) { exit 13 }
    exit 1
}

if ($Check) {
    if (-not $Quiet) { Write-Host 'Проверка завершена. Файл не записан (-Check).' }
    exit 0
}

if (-not $Out) {
    $Out = [System.IO.Path]::ChangeExtension($sourceFull, '.cpp')
}
$outFull = [System.IO.Path]::GetFullPath($Out)
try {
    [System.IO.File]::WriteAllText($outFull, $cpp, (New-Object System.Text.UTF8Encoding($false)))
}
catch {
    Write-Host ('[Ошибка записи файла] ' + (Get-DiagText 'Ошибка записи файла' @{ файл = $outFull }))
    exit 1
}

if (-not $Quiet -and -not ($Build -or $Run)) { Write-Host "Готово: $outFull" }

if ($Build -or $Run) {
    $exe = [System.IO.Path]::ChangeExtension($outFull, '.exe')
    $buildCode = Invoke-Build -Cpp $outFull -Exe $exe
    if ($buildCode -ne 0) { exit $buildCode }
    if ($Run) {
        if (-not $Quiet) { Write-Host '[НОСТАЛЬГИЯ] Запуск:' }
        & $exe
        exit $LASTEXITCODE
    }
}

exit 0
