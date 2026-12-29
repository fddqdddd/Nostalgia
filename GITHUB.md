# Как работать с GitHub нормально (а не «просто пуш в main»)

Коротко и по делу — на примере этого проекта.

## 0. Один раз настроить Git

```bash
git config --global user.name "Твоё Имя"
git config --global user.email "you@example.com"
```

Проверь:

```bash
git config --global --list
```

## 1. Создать репозиторий правильно

В папке проекта (один раз):

```bash
git init
git add .
git commit -m "Initial commit: НОСТАЛЬГИЯ compiler"
```

Потом создай пустой репозиторий на GitHub (без README/лицензии, если локально уже есть файлы) и привяжи:

```bash
git remote add origin https://github.com/<user>/<repo>.git
git branch -M main
git push -u origin main
```

`-u` нужно один раз: дальше можно просто `git push` / `git pull`.

## 2. Главное правило: не работай прямо в `main`

`main` — стабильная ветка. В ней должен быть код, который хотя бы собирается.

Для любой задачи делай ветку:

```bash
git switch -c feat/pzh-command
```

Примеры имён:
- `feat/...` — новая фича (`feat/pzh-command`)
- `fix/...` — баг (`fix/oracul-return`)
- `docs/...` — документация (`docs/github-guide`)
- `test/...` — тесты
- `refactor/...` — рефакторинг без изменения поведения

## 3. Нормальный рабочий цикл

```bash
# 1) Обновить main
git switch main
git pull

# 2) Создать ветку под задачу
git switch -c fix/windows-build

# 3) Работаешь, проверяешь
powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1

# 4) Смотришь, что изменилось
git status
git diff

# 5) Добавляешь только нужные файлы
git add nostalgia.ps1 tests/run-tests.ps1 README.md

# 6) Коммит с понятным смыслом
git commit -m "fix: use nostalgia.h include instead of inlined helpers"

# 7) Пушишь ветку
git push -u origin fix/windows-build
```

После этого на GitHub открываешь Pull Request в `main`.

## 4. Коммиты: маленькие и понятные

Плохо:
- `fix`
- `update`
- `asdf`
- один коммит на 2 недели и 50 unrelated изменений

Хорошо:
- `feat: add pzh politeness rule`
- `fix: restore UTF-8 BOM for PowerShell scripts`
- `docs: add GitHub workflow guide`
- `test: cover pzh command`

Правило: один коммит = одна логическая мысль.

## 5. Перед пушем всегда проверяй

```bash
git status
git diff --staged
```

И локально прогоняй тесты:

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1
```

Если тесты красные — не пушь «потом починю» в `main`.

## 6. Pull Request (PR) — это нормально

Даже если работаешь один, PR полезен:
- видно, что именно меняется;
- можно посмотреть diff перед merge;
- история чище.

Обычный поток:
1. ветка -> push
2. открыть PR
3. посмотреть diff
4. merge в `main`
5. удалить ветку

На GitHub после merge:

```bash
git switch main
git pull
git branch -d feat/pzh-command
```

## 7. Не коммить мусор

В репо не должны попадать:
- `*.exe`, временные `*.cpp`
- локальные логи/кеши
- случайные файлы вроде `_fixbom.ps1`

Для этого есть `.gitignore`.

Если файл уже случайно закоммитили:

```bash
git rm --cached путь\к\файлу
git commit -m "chore: stop tracking generated file"
```

## 8. Когда что-то сломалось

Посмотреть историю:

```bash
git log --oneline --max-count=10
```

Посмотреть, кто/что меняло строку:

```bash
git blame nostalgia.ps1
```

Временно спрятать незакоммиченные изменения:

```bash
git stash
git stash pop
```

Отменить изменения в одном файле (осторожно):

```bash
git restore путь\к\файлу
```

## 9. `.nos` и кодировки (важно для этого проекта)

- `.ps1` — UTF-8 **с BOM** (иначе PowerShell 5.1 ломает кириллицу).
- `.cmd` — UTF-8 без BOM, CRLF.
- `.nos`/`.md`/`.json` — UTF-8.

Перед коммитом полезно убедиться, что не сломал кодировки и не добавил мусор.

## 10. Минимальный «взрослый» набор

Если запомнить только это:

```bash
git switch main
git pull
git switch -c feat/my-task
# работа + тесты
git add <нужные файлы>
git commit -m "feat: ..."
git push -u origin feat/my-task
# PR -> merge -> удалить ветку
```

Это уже в 10 раз лучше, чем «всё в main и `git push --force` ночью».
