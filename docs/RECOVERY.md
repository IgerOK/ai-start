# Аварийное восстановление памяти

Плейбук на случаи, когда сессия оборвалась, файлы испортились или пропала
история. Все команды — для PowerShell (Windows). Порядок важен: **сначала
сохраните копию, потом лечите**.

## 0. Быстрая диагностика

```powershell
git status
git log --oneline -10
pwsh -File scripts/check-memory.ps1
```

Скрипт сам скажет, что не так: незакоммиченная память, отставание памяти от
кода, брошенный L1, замок сессии, битая кодировка.

## 1. Сессия оборвалась

Признаки: `.project-memory/.in-progress.md` в `status: open` или существует
`.git/ai-start.session.lock`.

```powershell
Get-Content .project-memory\.in-progress.md
git status -- .project-memory
```

Что делать:

1. Если `updated` свежий (меньше 2 часов) — сначала выясните, не работает ли
   вторая сессия. Не перезаписывайте L2.
2. Если это обрыв — восстановите заметки: допишите в конец
   `.project-memory/SESSIONS.md` запись `Восстановлено после обрыва` с полями
   из L1, затем закройте L1 (`status: closed`) и удалите замок.
3. Закоммитьте: `git add .project-memory; git commit -m "память: восстановление"`.

## 2. Файл памяти испорчен или обрезан

Посмотрите историю файла:

```powershell
git log --oneline -- .project-memory/TASK.md
git diff -- .project-memory/TASK.md
```

Вернуть последнюю закоммиченную версию:

```powershell
git checkout -- .project-memory/TASK.md
```

Вернуть версию из конкретного коммита:

```powershell
git show <sha>:.project-memory/TASK.md > .project-memory/TASK.md
```

Если файл не был закоммичен — ищите чекпойнт (раздел 4) или восстановите
содержимое вручную по L1 и SESSIONS.

## 3. Пропали коммиты (`reset --hard`, неудачный rebase)

`reflog` хранит всё, что было HEAD, ещё примерно 90 дней:

```powershell
git reflog
git reset --hard HEAD@{2}    # номер из reflog
```

Если коммит «потерялся» и не виден в reflog:

```powershell
git fsck --lost-found
git show <sha>
```

## 4. Чекпойнты памяти

Обычные коммиты с префиксом `память:` — это точки восстановления. Найти:

```powershell
git log --oneline --grep="память:"
```

Посмотреть состояние памяти на момент чекпойнта:

```powershell
git show <sha>:.project-memory/TASK.md
git diff <sha> -- .project-memory
```

Вернуть всю папку памяти к чекпойнту (код не трогается):

```powershell
git checkout <sha> -- .project-memory
git commit -m "память: откат к чекпойнту <sha>"
```

## 5. Git «висит»: `.git/index.lock`

Признак: любая git-команда падает с `Unable to create ... index.lock`.
Это след аварийного завершения.

```powershell
Get-Process git -ErrorAction SilentlyContinue
Remove-Item .git\index.lock
```

Удаляйте только если git-процессов нет — иначе испортите индекс.

## 6. Потеря машины или диска

Копию нужно делать заранее. Если не хотите помнить команды, попросите агента:
«Сделай bundle-копию истории в папку `<папка>`» — он запустит
`scripts/backup-memory.ps1`, проверит архив и покажет команды восстановления.

Источники восстановления, по надёжности:

1. **Remote** (GitHub): `git clone https://github.com/<user>/<repo>`.
2. **Bundle-копия** (см. `scripts/backup-memory.ps1`):

   ```powershell
   git bundle verify "D:\backups\ai-start-20261212-140000.bundle"
   git clone "D:\backups\ai-start-20261212-140000.bundle" ai-start-restored
   ```

3. Локальные копии проекта и IDE-история — в последнюю очередь.

Если нет ни remote, ни bundle — истории нет. Поэтому бэкап нужно делать
заранее, а remote подключать до того, как он понадобится.

## 7. Память отстаёт от кода

Признак: `check-memory.ps1` предупреждает о коммитах после последней записи
сессии.

```powershell
git log --oneline --since=<дата последней записи>
```

Что делать: прочитать изменения, обновить `CONTEXT.md` и `TASK.md`, дописать
в `SESSIONS.md` запись «догоняющая» с фактическим состоянием. Не удаляйте
старые записи — дополняйте.

## 8. Кодировка и переводы строк

Признаки: «кракозябры» вместо русского текста, `check-memory.ps1` жалуется
на BOM или CRLF.

```powershell
git checkout -- .project-memory
pwsh -File scripts/check-memory.ps1
```

Файлы памяти — UTF-8 без BOM, LF. Это задаёт `.gitattributes`
(`* text=auto eol=lf`), поэтому после `git checkout` кодировка приходит в
норму. Новые файлы создавайте в UTF-8 без BOM.

## 9. Правила безопасности при восстановлении

- Перед любым `reset --hard` и `checkout --` сделайте копию папки:
  `Copy-Item .project-memory .project-memory.bak -Recurse`.
- Не переписывайте `SESSIONS.md` и `DECISIONS.md` — только дополняйте.
- Не удаляйте `.git` «для чистоты»: там reflog и чекпойнты.
- Не работайте с репозиторием, который синхронизируется облаком прямо в
  момент работы (OneDrive/Dropbox поверх `.git` даёт конфликты и замки).
  Для офсайта используйте bundle-копию.
