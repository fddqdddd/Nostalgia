#requires -Version 5.1
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$project = Split-Path -Parent $root
$compiler = Join-Path $project 'nostalgia.ps1'
$headerPath = Join-Path $project 'nostalgia.h'
$headerText = [System.IO.File]::ReadAllText($headerPath, [System.Text.Encoding]::UTF8)
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('nos-tests-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null

$script:passed = 0
$script:failed = 0
$enc = New-Object System.Text.UTF8Encoding($false)

function Write-Nos {
    param([string]$Name, [string]$Content)
    $path = Join-Path $tmp $Name
    $text = $Content
    # Автодобавляем «пж», чтобы старые тесты не падали на правиле вежливости.
    # Не трогаем пустые файлы и файлы, где «пж» уже есть.
    if ($text.Trim().Length -gt 0 -and $text -notmatch '(?m)^\s*пж\s*[;.!]*\s*$') {
        $lines = @($text -split "`r?`n")
        $codeLines = 0
        $inBlock = $false
        foreach ($ln in $lines) {
            $t = $ln.Trim()
            if ($inBlock) { if ($t -match '\*/|мем_конец|кек_конец') { $inBlock = $false }; continue }
            if ($t -match '^(?:/\*|мем_начало|кек_начало)') { if ($t -notmatch '\*/|мем_конец|кек_конец') { $inBlock = $true }; continue }
            if ($t -match '^(?://|мем:|кек:|лол:|прикол:|анекдот:|шутка:|мемчик:)') { continue }
            if ($t.Length -gt 0 -and $t -notmatch '^[\{\}\(\);,\[\]]+$') { $codeLines++ }
        }
        $need = [int][math]::Floor($codeLines / 5)
        if ($need -gt 0) {
            $suffix = "`r`n" + ((1..$need | ForEach-Object { 'пж' }) -join "`r`n")
            $text = $text + $suffix
        }
    }
    [System.IO.File]::WriteAllText($path, $text, $enc)
    return $path
}

function Invoke-Nos {
    param([string]$Path, [string[]]$Extra = @())
    $params = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $compiler, '-Source', $Path) + $Extra
    $output = & powershell @params 2>&1 | Out-String
    return [pscustomobject]@{ Out = $output; Code = $LASTEXITCODE }
}

function Check {
    param([string]$Name, [bool]$Condition)
    if ($Condition) {
        $script:passed++
        Write-Host "  PASS  $Name"
    }
    else {
        $script:failed++
        Write-Host "  FAIL  $Name"
    }
}

try {
    Write-Host 'Тесты компилятора НОСТАЛЬГИЯ'
    Write-Host ''

    $good = Write-Nos 'good.nos' @'
67
юзай std;
мем: обязательный комментарий

плохо нян кот главная() {
  печать << "привет" << конец_строки;
  верни 0;
}
'@

    $r = Invoke-Nos $good
    Check 'обычный код компилируется' ($r.Code -eq 0)
    Check 'нян кот убран' ($r.Out -notmatch 'нян кот')
    Check 'нет ошибки 52' ($r.Out -notmatch 'Ошибка52')
    Check 'нет упрёка за комментарии' ($r.Out -notmatch 'конец света')

    $cppPath = Join-Path $tmp 'good.cpp'
    $cpp = [System.IO.File]::ReadAllText($cppPath, [System.Text.Encoding]::UTF8)
    Check 'голое 67 = iostream' ($cpp -match '#include <iostream>')
    Check 'в .cpp есть int main' ($cpp -match 'int\s+main\(')
    Check 'в .cpp есть cout' ($cpp -match 'cout <<')
    Check 'в .cpp есть // комментарий' ($cpp -match '// обязательный комментарий')
    Check 'в .cpp есть return 0' ($cpp -match 'return 0;')

    $noComment = Write-Nos 'nocomment.nos' @'
67
юзай std;
плохо нян кот главная() {
  верни 0;
}
'@
    $r = Invoke-Nos $noComment
    Check 'без комментария — ошибка' ($r.Out -match '\[Нет ни одного комментария\]')
    Check 'без комментария — код выхода 1' ($r.Code -eq 1)
    Check 'без комментария — .cpp не создан' (-not (Test-Path -LiteralPath ([System.IO.Path]::ChangeExtension($noComment, '.cpp'))))

    $with52 = Write-Nos 'error52.nos' @'
67
мем: комментарий есть, но цифра 52 пробралась в строку
плохо нян кот главная() {
  печать << "52" << конец_строки;
  верни 0;
}
'@
    $r = Invoke-Nos $with52
    Check 'цифра 52 — Ошибка52' ($r.Out -match 'Ошибка52')
    Check 'цифра 52 — код выхода 52' ($r.Code -eq 52)
    Check 'цифра 52 — нет упрёка за комментарии' ($r.Out -notmatch 'конец света')

    $inComment = Write-Nos 'error52comment.nos' @'
67
мем: тут в комментарии завалялось 52
плохо нян кот главная() { верни 0; }
'@
    $r = Invoke-Nos $inComment
    Check '52 в комментарии тоже считается' ($r.Code -eq 52)

    # --- директива 67 с аргументом ---
    $includes = Write-Nos 'includes.nos' @'
67 <vector>
67 "local.h"
67 algorithm
мем: проверка разных форм подключения
плохо нян кот главная() { верни 0; }
'@
    $r = Invoke-Nos $includes
    Check '67 с аргументами компилируется' ($r.Code -eq 0)
    $incCpp = [System.IO.File]::ReadAllText((Join-Path $tmp 'includes.cpp'), [System.Text.Encoding]::UTF8)
    Check '67 <vector>' ($incCpp -match '#include <vector>')
    Check '67 "local.h"' ($incCpp -match '#include "local.h"')
    Check '67 algorithm' ($incCpp -match '#include <algorithm>')

    # --- подключение .nos ---
    Write-Nos 'utils.nos' @'
мем:вспомогательный файл
плохо нян кот два_плюс_два() {
  верни 4;
}
'@ | Out-Null

    $withNosInclude = Write-Nos 'withinclude.nos' @'
67
67 "utils.nos"
юзай std;
мем: проверка подключения nos-файла
плохо нян кот главная() {
  печать << два_плюс_два() << конец_строки;
  верни 0;
}
'@
    $r = Invoke-Nos $withNosInclude
    Check 'подключение .nos компилируется' ($r.Code -eq 0)
    $incNosCpp = [System.IO.File]::ReadAllText((Join-Path $tmp 'withinclude.cpp'), [System.Text.Encoding]::UTF8)
    Check 'вставлена метка подключения' ($incNosCpp -match '// --- подключено: utils.nos ---')
    Check 'код из utils.nos вставлен' ($incNosCpp -match 'int\s+dva_plyus_dva\(')
    Check 'вызов подключённой функции' ($incNosCpp -match 'cout << dva_plyus_dva\(\)')
    Check 'комментарий utils.nos переведён' ($incNosCpp -match '//вспомогательный файл')
    Check 'в выводе нет плейсхолдеров' ($incNosCpp -notmatch '¤')

    $mentions67InComment = Write-Nos 'mentions67.nos' @'
67
мем: в этом комментарии написано 67 "utils.nos", но подключать его не надо
67 "utils.nos"
юзай std;
плохо нян кот главная() {
  верни два_плюс_два();
}
'@
    $r = Invoke-Nos $mentions67InComment
    Check '67 в комментарии не подключает файл' ($r.Code -eq 0)
    Check '67 в комментарии — нет ошибки цикла' ($r.Out -notmatch 'уже подключён')

    Write-Nos 'bad52inc.nos' @'
мем: тут спрятана цифра 52
плохо нян kot заглушка() { верни 0; }
'@ | Out-Null
    $withBadInclude = Write-Nos 'withbadinclude.nos' @'
67
67 "bad52inc.nos"
мем: основной файл чистый
плохо нян кот главная() { верни 0; }
'@
    $r = Invoke-Nos $withBadInclude
    Check 'Ошибка52 из подключённого файла' ($r.Out -match 'Ошибка52')
    Check 'Ошибка52 из включения — код 52' ($r.Code -eq 52)
    Check 'диагностика включения с именем файла' ($r.Out -match '\[bad52inc\.nos\]')

    Write-Nos 'cycle_a.nos' @'
67 "cycle_b.nos"
мем: a
'@ | Out-Null
    Write-Nos 'cycle_b.nos' @'
67 "cycle_a.nos"
мем: b
'@ | Out-Null
    $r = Invoke-Nos (Join-Path $tmp 'cycle_a.nos')
    Check 'циклическое подключение ловится' ($r.Code -eq 1)
    Check 'цикл подключения — диагностика' ($r.Out -match 'уже подключён')

    $memes = Write-Nos 'memes.nos' @'
67
69
228
1337
мем: проверка словаря
класс Кот { публично: строка кличка; };
плохо нян кот главная() {
  константа плохо n = 3;
  для (плохо i = 0; i ниже n; i++) {
    древний оракул (i близнец 1) { продолжай; }
    пока (да) { ломай; }
  }
  пробуй { бросай "авария"; } лови (...) { печать << "ок" << конец_строки; }
  верни 0;
}
'@
    $r = Invoke-Nos $memes
    Check 'сложный пример компилируется' ($r.Code -eq 0)
    $cpp2 = [System.IO.File]::ReadAllText((Join-Path $tmp 'memes.cpp'), [System.Text.Encoding]::UTF8)
    Check 'класс переведён' ($cpp2 -match 'class Kot')
    Check 'цикл for переведён' ($cpp2 -match 'for \(')
    Check 'try/catch переведён' ($cpp2 -match 'try \{')
    Check 'break переведён' ($cpp2 -match 'break;')
    Check 'cout переведён' ($cpp2 -match 'cout <<')

    $dict = & powershell -NoProfile -ExecutionPolicy Bypass -File $compiler -Memes 2>&1 | Out-String
    Check 'справочник мемов печатается' ($dict -match '67')
    Check 'в справочнике есть нян кот' ($dict -match 'нян кот')
    Check 'в справочнике описан 67 vector' ($dict -match '67 vector')

    $empty = Write-Nos 'empty.nos' ''
    $r = Invoke-Nos $empty
    Check 'пустой файл — ошибка' ($r.Code -eq 1)
    Check 'пустой файл — мем-диагностика' ($r.Out -match '\[Пустой файл\]')

    # --- случайный выбор строки из каталога ---
    $catalogText = [System.IO.File]::ReadAllText((Join-Path $project 'diagnostics.json'), [System.Text.Encoding]::UTF8)
    try {
        $null = $catalogText | ConvertFrom-Json
        Check 'diagnostics.json — валидный JSON' $true
    }
    catch {
        Check 'diagnostics.json — валидный JSON' $false
    }
    $seen = @{}
    for ($i = 0; $i -lt 10; $i++) {
        $rr = Invoke-Nos $noComment
        $lines = @($rr.Out -split "`r?`n" | Where-Object { $_ -match '\[Нет ни одного комментария\]' })
        if ($lines.Count -gt 0) { $seen[$lines[0]] = $true }
    }
    Check 'сообщения выбираются случайно' ($seen.Count -gt 1)

    # --- новые категории диагностики ---
    $semi = Write-Nos 'nosemi.nos' @'
67
мем: проверка пропущенной точки с запятой
плохо нян кот главная() {
  печать << "привет" << конец_строки
  верни 0;
}
'@
    $r = Invoke-Nos $semi
    Check 'пропущена ; — категория' ($r.Out -match '\[Пропущена ;\]')

    $broken = Write-Nos 'broken.nos' @'
67
мем: проверка скобок
плохо нян кот главная( {
  древний оракул (1 + 2 {
    верни 0;
  }
'@
    $r = Invoke-Nos $broken
    Check 'незакрытая скобка — категория' ($r.Out -match '\[Не закрыта \(\]|\[Не закрыта \{\]')
    Check 'сломанный код — ошибка' ($r.Code -eq 1)

    $divzero = Write-Nos 'divzero.nos' @'
67
юзай std;
мем: делим на ноль
плохо нян кот главная() {
  печать << 10 / 0 << конец_строки;
  верни 0;
}
'@
    $r = Invoke-Nos $divzero
    Check 'деление на ноль — категория' ($r.Out -match '\[Деление на ноль\]')

    $unused = Write-Nos 'unused.nos' @'
67
юзай std;
мем: неиспользуемая переменная
плохо нян кот главная() {
  плохо неиспользуемая = 7;
  печать << "ок" << конец_строки;
  верни 0;
}
'@
    $r = Invoke-Nos $unused
    Check 'неиспользуемая переменная — категория' ($r.Out -match '\[Неиспользуемая переменная\]')

    $forever = Write-Nos 'forever.nos' @'
67
юзай std;
мем: бесконечный цикл
плохо нян кот главная() {
  пока (да) { печать << "опять" << конец_строки; }
  верни 0;
}
'@
    $r = Invoke-Nos $forever
    Check 'бесконечный цикл — категория' ($r.Out -match '\[Бесконечный цикл\]')

    $dupimport = Write-Nos 'dupimport.nos' @'
67
67 <iostream>
юзай std;
мем: повторный импорт
плохо нян кот главная() {
  печать << "ок" << конец_строки;
  верни 0;
}
'@
    $r = Invoke-Nos $dupimport
    Check 'дублирующийся импорт — категория' ($r.Out -match '\[Дублирующийся импорт\]')

    # --- новые мемы: древний оракул / булочкассосиской / чайбутерброд ---
    $newMemes = Write-Nos 'newmemes.nos' @'
67
юзай std;
мем: проверка новых мемов
плохо нян кот главная() {
  плохо gg = 4;
  древний оракул(gg близнец 4) { печать << "1" << конец_строки; } отнюдь { печать << "2" << конец_строки; }
  древний оракул(gg неть 4) { печать << "3" << конец_строки; }
  древний оракул(gg выше 4) { печать << "4" << конец_строки; }
  древний оракул(gg ниже 4) { печать << "5" << конец_строки; }
  древний оракул(gg старшийбрат 4) { печать << "6" << конец_строки; }
  древний оракул(gg младшийбрат 4) { печать << "7" << конец_строки; }
  булочкассосиской(gg ниже 5) { gg++; }
  чайбутерброд(плохо i = 0; i младшийбрат 3; i++) { печать << i << конец_строки; }
  верни 0;
}
'@
    $r = Invoke-Nos $newMemes
    Check 'новые мемы компилируются' ($r.Code -eq 0)
    $cpp3 = [System.IO.File]::ReadAllText((Join-Path $tmp 'newmemes.cpp'), [System.Text.Encoding]::UTF8)
    Check 'древний оракул → if' ($cpp3 -match 'if\s*\(gg == 4\)')
    Check 'отнюдь → else' ($cpp3 -match '\}\s*else\s*\{')
    Check 'булочкассосиской → while' ($cpp3 -match 'while\s*\(gg < 5\)')
    Check 'чайбутерброд → for' ($cpp3 -match 'for\s*\(int i = 0;')
    Check 'близнец → ==' ($cpp3 -match 'gg == 4')
    Check 'неть → !=' ($cpp3 -match 'gg != 4')
    Check 'выше → >' ($cpp3 -match 'gg > 4')
    Check 'ниже → <' ($cpp3 -match 'gg < 4')
    Check 'старшийбрат → >=' ($cpp3 -match 'gg >= 4')
    Check 'младшийбрат → <=' ($cpp3 -match 'gg <= 4')

    # --- запрещённые конструкции: Скретч-детектор ---
    $scratchMessage = 'ДЛя того что-бы использовать эти слова пойди и поиграй в скретче)'
    $forbiddenCases = [ordered]@{
        'если'      = 'если (1 близнец 1) { верни 0; }'
        'повторять' = 'повторять (1) { верни 0; }'
        '=='        = 'плохо х = 1 == 1;'
        '<='        = 'плохо х = 1 <= 1;'
        '>='        = 'плохо х = 1 >= 1;'
        '>'         = 'плохо х = 2 > 1;'
        '<'         = 'плохо х = 1 < 2;'
        '!='        = 'плохо х = 1 != 2;'
    }
    $idx = 0
    foreach ($case in $forbiddenCases.GetEnumerator()) {
        $idx++
        $safeName = 'case' + $idx
        $body = "67`r`nмем: запрещённая конструкция $($case.Key)`r`n" +
                "плохо нян кот главная() {`r`n  $($case.Value)`r`n  верни 0;`r`n}`r`n"
        $badPath = Write-Nos ("forbidden-$safeName.nos") $body
        $r = Invoke-Nos $badPath
        Check ("запрещено «$($case.Key)» — точное сообщение") ($r.Out -match [regex]::Escape($scratchMessage))
        Check ("запрещено «$($case.Key)» — код 1") ($r.Code -eq 1)
        $badCpp = Join-Path $tmp ("forbidden-$safeName.cpp")
        Check ("запрещено «$($case.Key)» — .cpp не создан") (-not (Test-Path -LiteralPath $badCpp))
    }

    # Строки, комментарии и директивы 67 не должны ложно срабатывать.
    $safeForbidden = Write-Nos 'forbidden-safe.nos' @'
67
67 <vector>
мем: если повторять == <= >= > < != — это просто комментарий
плохо нян кот главная() {
  печать << "если повторять == <= >= > < !=" << конец_строки;
  верни 0;
}
'@
    $r = Invoke-Nos $safeForbidden
    Check 'запрещёнка в строке/комментарии/67 не ловится' ($r.Code -eq 0)
    Check 'запрещённое слово в строке не печатается как ошибка' ($r.Out -notmatch [regex]::Escape($scratchMessage))

    $pureRussian = Write-Nos 'purerussian.nos' @'
67
юзай стандарт;
мем: только русские мемы
плохо нян кот главная() {
  верни 0;
}
'@
    $r = Invoke-Nos $pureRussian
    $pureCpp = [System.IO.File]::ReadAllText((Join-Path $tmp 'purerussian.cpp'), [System.Text.Encoding]::UTF8)
    Check 'юзай стандарт → using namespace std' ($pureCpp -match 'using namespace std;')

    $english = Write-Nos 'english.nos' @'
67
юзай std;
мем: проверка английских команд
int главная() {
  return 0;
}
'@
    $r = Invoke-Nos $english
    Check 'английская команда — предупреждение' ($r.Out -match '\[Английская команда\]')
    Check 'английская команда — не ошибка' ($r.Code -eq 0)
    Check 'в словаре нет nyan cat' ($dict -notmatch 'nyan cat')

    $grammar = Join-Path $project 'vscode-nostalgia\syntaxes\nostalgia.tmLanguage.json'
    $grammarText = [System.IO.File]::ReadAllText($grammar, [System.Text.Encoding]::UTF8)
    try {
        $null = $grammarText | ConvertFrom-Json
        Check 'грамматика VS Code — валидный JSON' $true
    }
    catch {
        Check 'грамматика VS Code — валидный JSON' $false
    }
    Check 'грамматика знает про 67' ($grammarText -match 'include-directive')
    Check 'грамматика знает про мем-комментарии' ($grammarText -match 'comment\.line\.meme')
    Check 'грамматика знает древний оракул' ($grammarText -match 'древний')
    Check 'грамматика знает булочкассосиской' ($grammarText -match 'булочкассосиской')
    Check 'грамматика знает чайбутерброд' ($grammarText -match 'чайбутерброд')
    Check 'грамматика знает близнец' ($grammarText -match 'близнец')
    Check 'грамматика знает старшийбрат' ($grammarText -match 'старшийбрат')
    Check 'в грамматике нет nyan cat' ($grammarText -notmatch 'nyan')
    Check 'грамматика знает Натыкано' ($grammarText -match 'Натыкано')
    Check 'грамматика знает КрыскаЛариска' ($grammarText -match 'КрыскаЛариска')
    Check 'грамматика знает Я художник' ($grammarText -match 'Я художник')
    Check 'грамматика знает Подложить' ($grammarText -match 'Подложить')

    $with13 = Write-Nos 'error13.nos' @'
67
мем: тут завалялось 13
плохо нян кот главная() {
  плохо х = 13;
  верни 0;
}
'@
    $r = Invoke-Nos $with13
    Check 'число 13 — Ошибка13' ($r.Out -match 'Ошибка13')
    Check 'число 13 — код выхода 13' ($r.Code -eq 13)

    $withMat = Write-Nos 'mat.nos' @'
67
мем: тут pizdec в комментарии
плохо нян кот главная() {
  верни 0;
}
'@
    $r = Invoke-Nos $withMat
    Check 'мат — точное сообщение' ($r.Out -match '17654 - МАТИРШИНИК!!!!!')
    Check 'мат — код выхода 17654' ($r.Code -eq 17654)

    $newCmds = Write-Nos 'newcmds.nos' @'
67
67 <windows.h>
67 <fstream>
юзай стандарт;

мем: новые команды

плохо нян кот главная() {
  символ клавиша;
  древний оракул (Натыкано(клавиша)) {
    печать << клавиша << конец_строки;
  }

  древний оракул (КрыскаЛариска(левая)) {
    печать << "мышь" << конец_строки;
  }

  Я художник(круг, 5, 5, 2, '*');
  Я художник(квадрат, 1, 1, 3, 3, '#');

  Подложить файл("result.txt");
  файл << "привет" << конец_строки;
  файл.закрыть();

  верни 0;
}
'@
    $r = Invoke-Nos $newCmds
    Check 'новые команды компилируются' ($r.Code -eq 0)
    $newCppPath = Join-Path $tmp 'newcmds.cpp'
    if (Test-Path -LiteralPath $newCppPath) {
        $newCpp = [System.IO.File]::ReadAllText($newCppPath, [System.Text.Encoding]::UTF8)
        Check 'Натыкано читает клавишу' ($newCpp -match 'kbhit\(\) \? \(klavisha = getch\(\)')
        Check 'КрыскаЛариска — левая кнопка' ($newCpp -match 'GetAsyncKeyState\(VK_LBUTTON\)')
        Check 'Я художник — круг' ($newCpp -match 'ns_circle')
        Check 'Я художник — квадрат' ($newCpp -match 'ns_rectangle')
        Check 'Подложить создаёт ofstream' ($newCpp -match 'ofstream fayl')
        Check 'закрыть становится close' ($newCpp -match '\.close\(\)')
        Check '.cpp подключает одну библиотеку' ($newCpp -match '#include "nostalgia\.h"')
        Check 'в .cpp не вшит ns_pixel' ($newCpp -notmatch 'static void ns_pixel')
        Check 'художник добавил хелперы в nostalgia.h' ($headerText -match 'static void ns_pixel')
    }
    else {
        Check 'новые команды — файл .cpp создан' $false
    }

    # --- Пауза и UTF-8 в сгенерированном C++ ---
    $pauseSrc = Write-Nos 'pause.nos' @'
67
юзай стандарт;

мем: ждём клавишу и печатаем кириллицу

плохо нян кот главная() {
  печать << "Здравствуй" << конец_строки;
  Пауза;
  верни 0;
}
'@
    $r = Invoke-Nos $pauseSrc
    Check 'Пауза компилируется' ($r.Code -eq 0)
    $pauseCppPath = Join-Path $tmp 'pause.cpp'
    if (Test-Path -LiteralPath $pauseCppPath) {
        $pauseCpp = [System.IO.File]::ReadAllText($pauseCppPath, [System.Text.Encoding]::UTF8)
        Check 'Пауза стала ns_pause()' ($pauseCpp -match 'ns_pause\(\);')
        Check '.cpp подключает nostalgia.h для паузы' ($pauseCpp -match '#include "nostalgia\.h"')
        Check 'в .cpp не вшит ns_pause' ($pauseCpp -notmatch 'static void ns_pause')
        Check 'ns_pause живёт в nostalgia.h' ($headerText -match 'static void ns_pause\(\)')
        Check 'conio.h подключён в nostalgia.h' ($headerText -match '#include <conio\.h>')
        Check 'UTF-8 включается в nostalgia.h' ($headerText -match 'SetConsoleOutputCP\(65001\)')
        Check 'строка осталась кириллицей' ($pauseCpp -match '"Здравствуй"')
    }
    else {
        Check 'Пауза — файл .cpp создан' $false
    }

    # --- окна Win32 ---
    Check 'грамматика знает Окошко' ($grammarText -match 'Окошко')
    Check 'грамматика знает Красить' ($grammarText -match 'Красить')
    Check 'грамматика знает Живо' ($grammarText -match 'Живо')
    Check 'грамматика знает СоздамХомяка' ($grammarText -match 'СоздамХомяка')
    Check 'грамматика знает НарисуюХомяков' ($grammarText -match 'НарисуюХомяков')
    Check 'грамматика знает ХомякНажат' ($grammarText -match 'ХомякНажат')

    $winCmds = Write-Nos 'wincmds.nos' @'
67
юзай стандарт;

мем: проверка оконных команд

плохо нян кот главная() {
  Окошко("Тест", 200, 100);
  Красить(красный);
  Залить();
  Заполнить(1, 2, 3, 4);
  Шар(5, 5, 2);
  Черта(0, 0, 9, 9);
  Надпись("Привет", 1, 1, 20);
  древний оракул (Нажата(стрелка_вверх)) {
    Показать();
  }
  пока (Живо()) { Сон(10); }
  плохо кнопка = СоздамХомяка(1, 2, 30, 12, "Жми");
  НарисуюХомяков();
  древний оракул (ХомякНажат(кнопка)) {
    печать << "клик" << конец_строки;
  }
  ЗакрытьОкно();
  верни 0;
}
'@
    $r = Invoke-Nos $winCmds
    Check 'оконные команды компилируются' ($r.Code -eq 0)
    $winCppPath = Join-Path $tmp 'wincmds.cpp'
    if (Test-Path -LiteralPath $winCppPath) {
        $winCpp = [System.IO.File]::ReadAllText($winCppPath, [System.Text.Encoding]::UTF8)
        Check 'окно создаётся' ($winCpp -match 'ns_window_create\("Тест"')
        Check '.cpp подключает nostalgia.h для окон' ($winCpp -match '#include "nostalgia\.h"')
        Check 'в .cpp не вшит GDI-движок' ($winCpp -notmatch 'static void ns_window_create')
        Check 'GDI-движок живёт в nostalgia.h' ($headerText -match 'static void ns_window_create')
        Check 'цвет стал RGB' ($winCpp -match 'RGB\(255, 0, 0\)')
        Check 'стрелка стала VK_UP' ($winCpp -match 'ns_key_pressed\(VK_UP\)')
        Check 'цикл событий в nostalgia.h' ($headerText -match 'static bool ns_events')
        Check 'надпись в nostalgia.h' ($headerText -match 'static void ns_text')
        Check 'Сон стал Sleep' ($winCpp -match 'Sleep\(10\)')
        Check 'закрытие окна добавлено' ($winCpp -match 'ns_window_close')
        Check 'кнопка-хомяк создаётся' ($winCpp -match 'ns_hamster_create\(1, 2, 30, 12')
        Check 'хомяки рисуются' ($winCpp -match 'ns_hamsters_draw\(\)')
        Check 'клик по хомяку проверяется' ($winCpp -match 'ns_hamster_pressed\(knopka\)')
        Check 'обработчик клика мыши в nostalgia.h' ($headerText -match 'WM_LBUTTONDOWN')
    }
    else {
        Check 'оконные команды — файл .cpp создан' $false
    }

    # --- русские имена в C++ становятся латиницей ---
    $translitSrc = Write-Nos 'translit.nos' @'
67
юзай стандарт;

мем: проверка транслита имён

плохо нян кот главная() {
  плохо гг = 1;
  плохо ЖИзни игрока = 2;
  печать << гг << " " << ЖИзни игрока << конец_строки;
  верни 0;
}
'@
    $r = Invoke-Nos $translitSrc
    Check 'транслит компилируется' ($r.Code -eq 0)
    $translitCppPath = Join-Path $tmp 'translit.cpp'
    if (Test-Path -LiteralPath $translitCppPath) {
        $translitCpp = [System.IO.File]::ReadAllText($translitCppPath, [System.Text.Encoding]::UTF8)
        Check 'гг стал gg' ($translitCpp -match '\bint gg\s*=')
        Check 'ЖИзни игрока стал Jizni_Player' ($translitCpp -match '\bint Jizni_Player\s*=')
        $strip = '(?s)//[^\r\n]*|/\*.*?\*/|"(?:\\.|[^"\\])*"|\''(?:\\.|[^''\\])*\'''
        $codeOnly = [regex]::Replace($translitCpp, $strip, '')
        Check 'в C++-коде нет русских идентификаторов' ($codeOnly -notmatch '[\u0400-\u052F]')
    }
    else {
        Check 'транслит — файл .cpp создан' $false
    }

    # --- автоматическая сборка .exe и удаление временного .cpp ---
    $gppCmd = Get-Command g++.exe -ErrorAction SilentlyContinue
    $gpp = if ($gppCmd) { $gppCmd.Source } else { '' }
    if (-not $gpp -and $env:MINGW_GPP) { $gpp = [System.IO.Path]::GetFullPath($env:MINGW_GPP) }
    if (-not $gpp) {
        foreach ($candidate in @(
                (Join-Path $env:LOCALAPPDATA 'nostalgia\mingw64\bin\g++.exe'),
                'C:\mingw64\bin\g++.exe',
                'C:\msys64\mingw64\bin\g++.exe')) {
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { $gpp = $candidate; break }
        }
    }
    $hasGpp = $gpp -and (Test-Path -LiteralPath $gpp -PathType Leaf)
    Check 'g++ доступен для проверки автосборки' $hasGpp
    if ($hasGpp) {
        $buildSrc = Write-Nos 'autobuild.nos' @'
67
юзай стандарт;

мем: проверка автосборки

плохо нян кот главная() {
  печать << "auto" << конец_строки;
  верни 0;
}
'@
        $buildExe = [System.IO.Path]::ChangeExtension($buildSrc, '.exe')
        $buildCpp = [System.IO.Path]::ChangeExtension($buildSrc, '.cpp')
        foreach ($generated in @($buildExe, $buildCpp)) {
            if (Test-Path -LiteralPath $generated) { Remove-Item -LiteralPath $generated -Force }
        }
        $r = Invoke-Nos $buildSrc @('-Build', '-Quiet')
        Check '-Build собирает .exe' (($r.Code -eq 0) -and (Test-Path -LiteralPath $buildExe))
        Check '-Build удаляет временный .cpp' (-not (Test-Path -LiteralPath $buildCpp))

        $keepSrc = Write-Nos 'keepcpp.nos' @'
67
юзай стандарт;

мем: проверка -KeepCpp

плохо нян кот главная() {
  печать << "keep" << конец_строки;
  верни 0;
}
'@
        $keepCpp = [System.IO.Path]::ChangeExtension($keepSrc, '.cpp')
        $r = Invoke-Nos $keepSrc @('-Build', '-KeepCpp', '-Quiet')
        Check '-KeepCpp оставляет .cpp' (($r.Code -eq 0) -and (Test-Path -LiteralPath $keepCpp))

        # Вывод .exe: три «Здравствуй» в UTF-8, пауза не висит без консоли.
        $runSrc = Write-Nos 'runutf8.nos' @'
67
юзай стандарт;

мем: три привета и пауза в конце

плохо нян кот главная() {
  чайбутерброд(плохо i = 0; i ниже 3; i++) {
    печать << "Здравствуй" << конец_строки;
  }
  Пауза;
  верни 0;
}
'@
        $runExe = [System.IO.Path]::ChangeExtension($runSrc, '.exe')
        $r = Invoke-Nos $runSrc @('-Build', '-Quiet')
        Check 'пример с паузой собирается' (($r.Code -eq 0) -and (Test-Path -LiteralPath $runExe))
        if (Test-Path -LiteralPath $runExe) {
            $runOut = Join-Path $tmp 'runutf8.bin'
            & cmd.exe /c ('"' + $runExe + '" < nul > "' + $runOut + '" 2>&1') | Out-Null
            $raw = [System.IO.File]::ReadAllBytes($runOut)
            $text = [System.Text.Encoding]::UTF8.GetString($raw)
            Check 'exe печатает Здравствуй 3 раза' (([regex]::Matches($text, 'Здравствуй')).Count -eq 3)
            Check 'exe печатает кириллицу в UTF-8' ($text -match 'Здравствуй')
        }
    }

    $compilerText = [System.IO.File]::ReadAllText($compiler, [System.Text.Encoding]::UTF8)
    Check 'компилятор линкует gdi32' ($compilerText -match '-lgdi32')
    Check 'компилятор удаляет .cpp после сборки' ($compilerText -match 'Remove-Item -LiteralPath \$Cpp')
    Check 'компилятор вставляет только #include nostalgia.h' ($compilerText -match '\$prefix = \$header \+ ''#include "nostalgia\.h"''')
    Check 'компилятор не вшивает простыню хелперов' ($compilerText -notmatch '\$prefix \+= \$utf8Console')
    Check 'компилятор ищет заголовок через -I' ($compilerText.Contains("'-I' `$PSScriptRoot"))
    Check 'nostalgia.h существует' (Test-Path -LiteralPath $headerPath)
    Check 'nostalgia.h с include guard' ($headerText -match '#ifndef NOSTALGIA_H')

    $launcher = [System.IO.File]::ReadAllText((Join-Path $project 'nostalgia.cmd'), [System.Text.Encoding]::UTF8)
    Check 'nostalgia.cmd показывает меню' ($launcher -match '1 - \.nos \^>\^> \.exe')
    Check 'nostalgia.cmd экранирует >> в заголовке' ($launcher -match 'title .*\.nos \^>\^> \.exe')
    Check 'nostalgia.cmd не съедает >> как перенаправление' ($launcher -notmatch '(?m)^echo   1 - \.nos >>')
    Check 'nostalgia.cmd чистит пробелы в выборе' ($launcher -match 'set "CHOICE=%CHOICE: =%"')
    Check 'nostalgia.cmd меню 1-5' (($launcher -match 'i_am_an_ideot') -and ($launcher -match 'quit'))
    Check 'nostalgia.cmd пункт 1 спрашивает файл' ($launcher -match 'set /p "NOS_SOURCE=')
    Check 'nostalgia.cmd включает UTF-8 в консоли' ($launcher -match 'chcp 65001 >nul')
    Check 'nostalgia.cmd не прячет stdin от проверки' ($launcher -notmatch 'IsInputRedirected" <nul')
    Check 'nostalgia.cmd больше не трогает OLDCP' ($launcher -notmatch 'OLDCP')
    Check 'nostalgia.cmd включает автосборку в меню' ($launcher -match '"%NOS_SOURCE%" -Build <nul')
    Check 'nostalgia.cmd включает автосборку в аргументах' ($launcher -match '%\* -Build <nul')
    Check 'nostalgia.cmd не вызывает build-mingw' ($launcher -notmatch 'build-mingw')

    Check 'build-mingw.cmd удалён' (-not (Test-Path -LiteralPath (Join-Path $project 'build-mingw.cmd')))
    $launcherBytes = [System.IO.File]::ReadAllBytes((Join-Path $project 'nostalgia.cmd'))
    Check 'nostalgia.cmd в UTF-8' ([System.Text.Encoding]::UTF8.GetString($launcherBytes) -match 'НОСТАЛЬГИЯ')
    Check 'nostalgia.cmd без BOM' (-not ($launcherBytes.Length -ge 3 -and $launcherBytes[0] -eq 0xEF -and $launcherBytes[1] -eq 0xBB -and $launcherBytes[2] -eq 0xBF))
    Check 'nostalgia.cmd с CRLF' ([System.Text.Encoding]::ASCII.GetString($launcherBytes) -match "`r`n")
    $installerCmd = [System.IO.File]::ReadAllText((Join-Path $project 'install-vscode.cmd'), [System.Text.Encoding]::UTF8)
    Check 'install-vscode.cmd включает UTF-8 в консоли' ($installerCmd -match 'chcp 65001 >nul')

    # --- рабочие примеры не должны ругаться без причины ---
    $falsePositivePattern = '\[(?:Пропущена ;|Неинициализированная переменная|Необъявленная функция|Неверный порядок импортов|Имя слишком короткое|Функция слишком длинная)\]'
    foreach ($name in @('oracul', 'test')) {
        $examplePath = Join-Path $project ('examples\' + $name + '.nos')
        $r = Invoke-Nos $examplePath @('-Check')
        Check "$name без ложных диагностик" ($r.Out -notmatch $falsePositivePattern)
    }

    $testExample = [System.IO.File]::ReadAllText((Join-Path $project 'examples\test.nos'), [System.Text.Encoding]::UTF8)
    Check 'test.nos печатает Здравствуй' ($testExample -match '"Здравствуй"')
    Check 'test.nos печатает три раза циклом' ($testExample -match 'иуда ниже 3')
    Check 'test.nos больше не печатает ДРАТУЙ' ($testExample -notmatch 'ДРАТУЙ')
    Check 'test.nos ждёт клавишу' ($testExample -match 'Пауза;')
    $oraculExample = [System.IO.File]::ReadAllText((Join-Path $project 'examples\oracul.nos'), [System.Text.Encoding]::UTF8)
    Check 'oracul.nos ждёт клавишу' ($oraculExample -match 'Пауза;')

    # const int и списки объявлений не должны считаться «объявлением int».
    $constSrc = Write-Nos 'constdecl.nos' @'
67
юзай стандарт;
мем: проверка const и списков объявлений

плохо нян кот главная() {
  константа плохо A = 1;
  константа плохо B = 2;
  плохо C = 3, D = 4;
  печать << A << B << C << D << конец_строки;
  верни 0;
}
'@
    $r = Invoke-Nos $constSrc @('-Check')
    Check 'const int и списки объявлений компилируются' ($r.Code -eq 0)
    Check 'const int не даёт ложных диагностик' ($r.Out -notmatch '\[(?:Повторное объявление|Неинициализированная переменная|Необъявленная переменная)\]')

    # --- вежливость: команда пж ---
    $politeSrc = Write-Nos 'polite.nos' @'
67
юзай стандарт;
мем: вежливый код
пж
плохо нян кот главная() {
  печать << "привет" << конец_строки;
  верни 0;
}
'@
    $r = Invoke-Nos $politeSrc
    Check 'пж компилируется как вежливый код' ($r.Code -eq 0)

    $rudeSrc = Join-Path $tmp 'rude.nos'
    [System.IO.File]::WriteAllText($rudeSrc, @'
67
юзай стандарт;
мем: невежливый код
плохо нян кот главная() {
  плохо а = 1;
  плохо б = 2;
  плохо в = 3;
  плохо г = 4;
  плохо д = 5;
  печать << а << б << в << г << д << конец_строки;
  верни 0;
}
'@, $enc)
    $r = Invoke-Nos $rudeSrc
    Check 'без пж — ошибка вежливости' ($r.Out -match 'Недостаточно вежливо')
    Check 'без пж — код выхода 1' ($r.Code -eq 1)

    $lickerSrc = Write-Nos 'licker.nos' @'
67
юзай стандарт;
мем: слишком вежливо
пж
пж
пж
пж
пж
плохо нян кот главная() {
  пж
  печать << "хай" << конец_строки;
  пж
  верни 0;
}
'@
    $r = Invoke-Nos $lickerSrc
    Check 'слишком много пж — подлиза' ($r.Out -match 'Подлиза!!!!! ЗАпретить!!!')
    Check 'слишком много пж — код выхода 1' ($r.Code -eq 1)

    # --- help / rules / i_am_an_ideot ---
    $helpPath = Join-Path $project 'НОСТАЛЬГИЯ-команды.txt'
    $helpExisted = Test-Path -LiteralPath $helpPath
    $helpOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $compiler -Help 2>&1 | Out-String
    Check 'help печатает команды' ($helpOut -match 'i_am_an_ideot')
    Check 'help печатает правила автосборки' ($helpOut -match '\-KeepCpp')
    Check 'help создаёт .txt с командами' (Test-Path -LiteralPath $helpPath)
    if (Test-Path -LiteralPath $helpPath) {
        $helpTxt = [System.IO.File]::ReadAllText($helpPath, [System.Text.Encoding]::UTF8)
        Check 'в .txt есть меню 1-5' (($helpTxt -match '1  \.nos') -and ($helpTxt -match '5  quit'))
        if (-not $helpExisted) { Remove-Item -LiteralPath $helpPath -Force -ErrorAction SilentlyContinue }
    }
    else {
        Check 'в .txt есть меню 1-5' $false
    }

    $rulesOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $compiler -Rules 2>&1 | Out-String
    Check 'rules объясняет правила' ($rulesOut -match 'ПРАВИЛА НОСТАЛЬГИИ')
    Check 'rules содержит запрет Скретча' ($rulesOut -match [regex]::Escape('пойди и поиграй в скретче'))

    $idiotOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $compiler -Idiot 2>&1 | Out-String
    Check 'i_am_an_ideot шутит' ($idiotOut -match 'ДА ну правда\?|Поздравляю\.|Ну ты и гений|Скретч по тебе|Ладно, допустим|Компилятор поверил|Ты уверен')

    $manifestPath = Join-Path $project 'vscode-nostalgia\package.json'
    $manifestText = [System.IO.File]::ReadAllText($manifestPath, [System.Text.Encoding]::UTF8)
    try {
        $manifest = $manifestText | ConvertFrom-Json
        Check 'манифест VS Code — валидный JSON' $true
        $hasActivation = ($manifest.PSObject.Properties.Name -contains 'activationEvents')
        Check 'манифест без activationEvents (иначе VS Code ругается и не грузит подсветку)' (-not $hasActivation)
        $langOk = @($manifest.contributes.languages | Where-Object { $_.id -eq 'nostalgia' -and $_.extensions -contains '.nos' }).Count -gt 0
        Check 'манифест регистрирует язык nostalgia для .nos' $langOk
        $grammarOk = @($manifest.contributes.grammars | Where-Object { $_.language -eq 'nostalgia' -and $_.scopeName -eq 'source.nostalgia' }).Count -gt 0
        Check 'манифест подключает грамматику source.nostalgia' $grammarOk
        $iconThemeOk = @($manifest.contributes.iconThemes | Where-Object { $_.id -eq 'nostalgia-icons' -and $_.path -match 'nostalgia-icon-theme\.json' }).Count -gt 0
        Check 'манифест подключает тему иконок nostalgia-icons' $iconThemeOk
        $oldIcon = @($manifest.contributes.languages | Where-Object { $_.PSObject.Properties.Name -contains 'icon' }).Count -gt 0
        Check 'в languages нет старого поля icon' (-not $oldIcon)
        Check 'иконка тролфейса существует' (Test-Path -LiteralPath (Join-Path $project 'vscode-nostalgia\icons\trollface.svg'))
        $iconThemePath = Join-Path $project 'vscode-nostalgia\icons\nostalgia-icon-theme.json'
        Check 'файл темы иконок существует' (Test-Path -LiteralPath $iconThemePath)
        if (Test-Path -LiteralPath $iconThemePath) {
            $themeText = [System.IO.File]::ReadAllText($iconThemePath, [System.Text.Encoding]::UTF8)
            try {
                $theme = $themeText | ConvertFrom-Json
                $themeOk = ($theme.fileExtensions.PSObject.Properties.Name -contains 'nos') -and
                    ($theme.languageIds.PSObject.Properties.Name -contains 'nostalgia') -and
                    ($themeText -match 'trollface\.svg')
                Check 'тема иконок связывает .nos с тролфейсом' $themeOk
            }
            catch {
                Check 'тема иконок связывает .nos с тролфейсом' $false
            }
        }
        else {
            Check 'тема иконок связывает .nos с тролфейсом' $false
        }
    }
    catch {
        Check 'манифест VS Code — валидный JSON' $false
        Check 'манифест без activationEvents (иначе VS Code ругается и не грузит подсветку)' $false
        Check 'манифест регистрирует язык nostalgia для .nos' $false
        Check 'манифест подключает грамматику source.nostalgia' $false
        Check 'манифест подключает тему иконок nostalgia-icons' $false
        Check 'в languages нет старого поля icon' $false
        Check 'иконка тролфейса существует' $false
        Check 'файл темы иконок существует' $false
        Check 'тема иконок связывает .nos с тролфейсом' $false
    }

    $installerText = [System.IO.File]::ReadAllText((Join-Path $project 'install-vscode.ps1'), [System.Text.Encoding]::UTF8)
    Check 'install-vscode задаёт тип .nos' ($installerText -match [regex]::Escape('Великий и неповторимый .nos'))
    Check 'install-vscode пишет тип и в SystemFileAssociations' ($installerText -match 'SystemFileAssociations\\\.nos')
    Check 'install-vscode обновляет Проводник' ($installerText -match 'SHChangeNotify')
    Check 'install-vscode включает тему иконок' ($installerText -match 'workbench\.iconTheme')
    $projectSettings = Join-Path $project '.vscode\settings.json'
    if (Test-Path -LiteralPath $projectSettings) {
        $settingsText = [System.IO.File]::ReadAllText($projectSettings, [System.Text.Encoding]::UTF8)
        Check 'в настройках проекта включена тема иконок' ($settingsText -match '"workbench\.iconTheme"\s*:\s*"nostalgia-icons"')
    }
    else {
        Check 'в настройках проекта включена тема иконок' $false
    }
}
finally {
    Write-Host ''
    Write-Host "Итого: $script:passed passed, $script:failed failed"
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    if ($script:failed -gt 0) { exit 1 }
}
