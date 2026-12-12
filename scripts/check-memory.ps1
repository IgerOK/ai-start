#requires -Version 5.1
<#
Проверка протокола и памяти ai-start.

Использование:
    pwsh -File scripts/check-memory.ps1 [-Root <путь>] [-SkipGit]

Проверяет:
  - указатель AGENTS.md: template/AGENTS.md в нулевом репозитории,
    корневой AGENTS.md в развёрнутом проекте;
  - обязательные файлы шаблона;
  - идентичность копий протокола (template и живая, если она есть);
  - версию протокола в первой строке и её упоминание в README/CHANGELOG;
  - чистоту шаблонов (без проектных данных);
  - лимиты строк (шаблоны и живая память);
  - маркеры status;
  - TASK: валидный статус и заполненный следующий шаг;
  - SESSIONS: пять полей в записи, хронологический порядок, не больше 8;
  - DECISIONS: уникальные ID, синхронизация индекса, цели superseded;
  - кодировку: UTF-8, без BOM, LF;
  - отсутствие секретов;
  - .gitattributes с eol=lf;
  - git-состояние: незакоммиченная память, отставание памяти от кода,
    замок сессии, брошенный L1 (предупреждения).

Код возврата: 0 — OK, 1 — есть ошибки.
#>
[CmdletBinding()]
param(
    [string]$Root,
    [switch]$SkipGit
)

$ErrorActionPreference = 'Stop'

if (-not $Root) {
    $Root = Split-Path -Parent $PSScriptRoot
}
$Root = (Resolve-Path -LiteralPath $Root).Path

try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$script:errors = New-Object 'System.Collections.Generic.List[string]'
$script:warnings = New-Object 'System.Collections.Generic.List[string]'
$script:checked = 0

function Add-Check { $script:checked++ }
function Fail([string]$Message) { $script:errors.Add($Message) }
function Warn([string]$Message) { $script:warnings.Add($Message) }

function Rel([string]$Path) {
    $full = [IO.Path]::GetFullPath($Path)
    if ($full.StartsWith($Root, [StringComparison]::OrdinalIgnoreCase)) {
        return $full.Substring($Root.Length).TrimStart([char[]]@('\', '/'))
    }
    return $full
}

function Test-File([string]$Path) {
    Add-Check
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        Fail ('нет файла: ' + (Rel $Path))
        return $false
    }
    return $true
}

function Read-Text([string]$Path) {
    $utf8 = New-Object System.Text.UTF8Encoding($false, $true)
    try {
        return $utf8.GetString([System.IO.File]::ReadAllBytes($Path))
    } catch {
        Fail ('не валидный UTF-8: ' + (Rel $Path))
        return $null
    }
}

function Get-Lines([string]$Text) {
    if ($null -eq $Text) { return 0 }
    return ($Text -split "`r?`n").Count
}

function Strip-Comments([string]$Text) {
    if ($null -eq $Text) { return '' }
    return [regex]::Replace($Text, '(?s)<!--.*?-->', '')
}

function Test-Encoding([string]$Path) {
    Add-Check
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        Fail ('BOM в файле (нужен UTF-8 без BOM): ' + (Rel $Path))
    }
    for ($i = 0; $i -lt $bytes.Length; $i++) {
        if ($bytes[$i] -eq 13) {
            Fail ('CRLF в файле (нужен LF): ' + (Rel $Path))
            break
        }
    }
    Read-Text $Path | Out-Null
}

function Invoke-Git {
    param([string[]]$Arguments)
    try {
        $output = & git -C $Root @Arguments 2>$null
        return [pscustomobject]@{ Code = $LASTEXITCODE; Output = (($output | Out-String).Trim()) }
    } catch {
        return $null
    }
}

$rootAgents = Join-Path $Root 'AGENTS.md'
$tplDir = Join-Path (Join-Path $Root 'template') '.project-memory'
$tplAgents = Join-Path (Join-Path $Root 'template') 'AGENTS.md'
$liveDir = Join-Path $Root '.project-memory'
$hasLive = Test-Path -LiteralPath $liveDir -PathType Container

# 1. Указатель AGENTS.md: в развёрнутом проекте — корневой, в нулевом —
#    template/AGENTS.md (в публикуемом репозитории живой памяти нет).
$pointer = if ($hasLive) { $rootAgents } else { $tplAgents }
if (Test-File $pointer) {
    $rootText = Read-Text $pointer
    Add-Check
    if ($rootText -notmatch '\.project-memory/AGENTS\.md') {
        Fail ((Rel $pointer) + ': нет указателя на .project-memory/AGENTS.md')
    }
    $rootLines = Get-Lines $rootText
    Add-Check
    if ($rootLines -gt 25) {
        Fail ((Rel $pointer) + ": $rootLines строк, указатель должен быть <= 25")
    }
}
if (-not $hasLive -and (Test-Path -LiteralPath $rootAgents -PathType Leaf)) {
    Add-Check
    Warn 'нулевой репозиторий: корневой AGENTS.md не ожидается (проверяется template/AGENTS.md)'
}

# 2. Обязательные файлы шаблона.
$required = @(
    'AGENTS.md', 'TASK.md', 'QUESTIONS.md', 'CONTEXT.md',
    'DECISIONS.md', 'SESSIONS.md', '.in-progress.md', 'README.md'
)
foreach ($name in $required) {
    Test-File (Join-Path $tplDir $name) | Out-Null
}
Test-File (Join-Path (Join-Path $tplDir 'archive') 'README.md') | Out-Null

# 3. Копии протокола идентичны.
$canonical = Join-Path $tplDir 'AGENTS.md'
$live = Join-Path $liveDir 'AGENTS.md'
if ((Test-Path -LiteralPath $canonical) -and (Test-Path -LiteralPath $live)) {
    Add-Check
    $h1 = (Get-FileHash -LiteralPath $canonical -Algorithm SHA256).Hash
    $h2 = (Get-FileHash -LiteralPath $live -Algorithm SHA256).Hash
    if ($h1 -ne $h2) {
        Fail 'копии протокола различаются: template/.project-memory/AGENTS.md и .project-memory/AGENTS.md'
    }
}

# 4. Версия протокола.
$version = $null
if (Test-Path -LiteralPath $canonical) {
    Add-Check
    $head = (((Read-Text $canonical) -split "`r?`n") | Select-Object -First 10) -join "`n"
    $m = [regex]::Match($head, 'protocol:\s*ai-start\s+(v\d+\.\d+)')
    if (-not $m.Success) {
        Fail 'template AGENTS.md: в первых 10 строках нужна строка "protocol: ai-start vX.Y"'
    } else {
        $version = $m.Groups[1].Value
    }
}

if ($version) {
    foreach ($rel in @('README.md', 'CHANGELOG.md')) {
        $p = Join-Path $Root $rel
        if (Test-Path -LiteralPath $p) {
            Add-Check
            if ((Read-Text $p) -notmatch [regex]::Escape($version)) {
                Warn ("$rel не упоминает версию протокола $version")
            }
        }
    }
}

# 5. Шаблоны остаются чистыми.
function Test-TemplateClean([string]$Name, [string]$Pattern, [string]$Message) {
    $p = Join-Path $tplDir $Name
    if (-not (Test-Path -LiteralPath $p)) { return }
    Add-Check
    $clean = Strip-Comments (Read-Text $p)
    if ($clean -match $Pattern) {
        Fail ('шаблон ' + $Name + ': ' + $Message)
    }
}
Test-TemplateClean 'TASK.md' '(?m)^\S+:\s*(active|blocked|done)\s*$' 'статус должен оставаться idle'
Test-TemplateClean '.in-progress.md' '(?m)^status:\s*open\s*$' 'статус должен оставаться closed'
Test-TemplateClean 'SESSIONS.md' '(?m)^##\s+\d{4}-\d{2}-\d{2}' 'не должно быть записей сессий'
Test-TemplateClean 'DECISIONS.md' '(?m)^##\s+D-\d{3}' 'не должно быть решений'

# 6. Лимиты строк.
$limits = [ordered]@{
    'TASK.md'      = 60
    'QUESTIONS.md' = 60
    'CONTEXT.md'   = 60
    'SESSIONS.md'  = 60
    'DECISIONS.md' = 250
}
foreach ($name in $limits.Keys) {
    foreach ($dir in @($liveDir, $tplDir)) {
        $p = Join-Path $dir $name
        if (-not (Test-Path -LiteralPath $p)) { continue }
        Add-Check
        $n = Get-Lines (Read-Text $p)
        if ($n -gt $limits[$name]) {
            Fail ((Rel $p) + ": $n строк, лимит $($limits[$name])")
        }
    }
}

# 7. Маркеры status.
foreach ($p in @((Join-Path $liveDir '.in-progress.md'), (Join-Path $tplDir '.in-progress.md'))) {
    if (-not (Test-Path -LiteralPath $p)) { continue }
    Add-Check
    $text = Strip-Comments (Read-Text $p)
    if ($text -notmatch '(?m)^status:\s*(open|closed)\s*$') {
        Fail ((Rel $p) + ': status должен быть "open" или "closed"')
    }
}

# 8. TASK: валидный статус и заполненный следующий шаг.
$taskPath = Join-Path $liveDir 'TASK.md'
if (Test-Path -LiteralPath $taskPath) {
    $task = Strip-Comments (Read-Text $taskPath)
    Add-Check
    $sm = [regex]::Match($task, '(?m)^Статус:\s*(\S+)')
    if (-not $sm.Success) {
        Fail 'TASK.md: не найдено поле "Статус:"'
    } else {
        $status = $sm.Groups[1].Value.Trim()
        if ($status -notin @('idle', 'active', 'blocked', 'done')) {
            Fail ("TASK.md: недопустимый статус '$status'")
        }
        if ($status -in @('active', 'blocked')) {
            $ns = [regex]::Match($task, '(?ms)^Следующий конкретный шаг:\s*(.*?)(?=^\S[^:]*:\s*|\z)')
            $value = ($ns.Groups[1].Value -replace '\s+', ' ').Trim()
            if (-not $value) {
                Fail 'TASK.md: пустой следующий шаг при статусе ' + $status
            }
        }
    }
}

# 9. SESSIONS: поля, порядок, количество.
$sessPath = Join-Path $liveDir 'SESSIONS.md'
if (Test-Path -LiteralPath $sessPath) {
    $sess = Strip-Comments (Read-Text $sessPath)
    $entries = [regex]::Matches($sess, '(?ms)^##\s+\d{4}-\d{2}-\d{2}.*?(?=^##\s+\d{4}-\d{2}-\d{2}|\z)')
    Add-Check
    if ($entries.Count -gt 8) {
        Warn ("SESSIONS.md: $($entries.Count) записей, пора перенести старые в archive/ (максимум 8)")
    }
    foreach ($entry in $entries) {
        Add-Check
        $bullets = [regex]::Matches($entry.Value, '(?m)^-\s+\S[^\n]*$').Count
        if ($bullets -lt 5) {
            $title = (($entry.Value -split "`n")[0]).Trim()
            Fail ("SESSIONS.md: в записи '$title' $bullets полей, ожидается 5")
        }
    }
    Add-Check
    $dates = @([regex]::Matches($sess, '(?m)^##\s+(\d{4}-\d{2}-\d{2})') | ForEach-Object {
        [datetime]::ParseExact($_.Groups[1].Value, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
    })
    for ($i = 1; $i -lt $dates.Count; $i++) {
        if ($dates[$i] -lt $dates[$i - 1]) {
            Fail 'SESSIONS.md: записи должны идти по времени (новые дописываются в конец)'
            break
        }
    }
}

# 10. DECISIONS: ID, индекс, superseded.
$decPath = Join-Path $liveDir 'DECISIONS.md'
if (Test-Path -LiteralPath $decPath) {
    $dec = Strip-Comments (Read-Text $decPath)
    $entryMatches = [regex]::Matches($dec, '(?ms)^##\s+(D-\d{3})\b.*?(?=^##\s+D-\d{3}|\z)')
    $allIds = @()
    $active = @()
    foreach ($m in $entryMatches) {
        $id = $m.Groups[1].Value
        $allIds += $id
        if ($m.Value -notmatch 'superseded:\s*(D-\d{3})') {
            $active += $id
        }
    }

    Add-Check
    $dups = $allIds | Group-Object | Where-Object { $_.Count -gt 1 }
    if ($dups) {
        Fail ('DECISIONS.md: повторяющиеся ID: ' + (($dups | ForEach-Object { $_.Name }) -join ', '))
    }

    Add-Check
    foreach ($m in $entryMatches) {
        $s = [regex]::Match($m.Value, 'superseded:\s*(D-\d{3})')
        if ($s.Success -and ($allIds -notcontains $s.Groups[1].Value)) {
            Fail ('DECISIONS.md: ' + $m.Groups[1].Value + ' заменено неизвестным ' + $s.Groups[1].Value)
        }
    }

    Add-Check
    $indexIds = @([regex]::Matches($dec, '(?m)^-\s+(D-\d{3})\b') | ForEach-Object { $_.Groups[1].Value })
    $missing = @($active | Where-Object { $indexIds -notcontains $_ })
    $ghost = @($indexIds | Where-Object { $active -notcontains $_ })
    if ($missing.Count -gt 0) {
        Fail ('DECISIONS.md: нет в индексе активных: ' + ($missing -join ', '))
    }
    if ($ghost.Count -gt 0) {
        Fail ('DECISIONS.md: индекс содержит неизвестные или неактивные: ' + ($ghost -join ', '))
    }
}

# 11. Кодировка всех Markdown-файлов памяти.
foreach ($dir in @($tplDir, $liveDir)) {
    if (-not (Test-Path -LiteralPath $dir)) { continue }
    Get-ChildItem -LiteralPath $dir -Recurse -File -Filter '*.md' -Force | ForEach-Object {
        Test-Encoding $_.FullName
    }
}

# 12. Секреты.
$secretPatterns = @(
    'ghp_[A-Za-z0-9]{20,}',
    'github_pat_[A-Za-z0-9_]{20,}',
    'sk-[A-Za-z0-9]{20,}',
    'AKIA[0-9A-Z]{16}',
    'xox[baprs]-[A-Za-z0-9-]{10,}',
    '-----BEGIN [A-Z ]*PRIVATE KEY-----'
)
$scanDirs = @($tplDir, $liveDir) | Where-Object { Test-Path -LiteralPath $_ }
$files = @()
foreach ($dir in $scanDirs) {
    $files += Get-ChildItem -LiteralPath $dir -Recurse -File -Force
}
Add-Check
foreach ($file in $files) {
    $text = Read-Text $file.FullName
    foreach ($pattern in $secretPatterns) {
        if ($text -match $pattern) {
            Fail ('похоже на секрет в ' + (Rel $file.FullName) + ' (шаблон: ' + $pattern + ')')
        }
    }
}

# 13. .gitattributes.
$gitAttributes = Join-Path $Root '.gitattributes'
Add-Check
if (-not (Test-Path -LiteralPath $gitAttributes)) {
    Fail '.gitattributes отсутствует'
} elseif ((Read-Text $gitAttributes) -notmatch 'eol=lf') {
    Fail '.gitattributes: нужен eol=lf'
}

# 14. Git-состояние (предупреждения).
if (-not $SkipGit -and (Test-Path -LiteralPath (Join-Path $Root '.git'))) {
    $shallow = Invoke-Git @('rev-parse', '--is-shallow-repository')
    if ($null -eq $shallow -or $shallow.Code -ne 0) {
        Warn 'git недоступен: git-проверки пропущены'
    } elseif ($shallow.Output -ne 'true') {
        if ($hasLive) {
            $memCommit = Invoke-Git @('log', '-1', '--format=%H', '--', '.project-memory')
            if ($null -ne $memCommit -and $memCommit.Code -eq 0 -and $memCommit.Output) {
                $log = Invoke-Git @('log', '--oneline', ($memCommit.Output + '..HEAD'), '--', '.', ':!.project-memory')
                if ($null -ne $log -and $log.Code -eq 0 -and $log.Output) {
                    $count = ($log.Output -split "`n").Count
                    Warn ("есть $count коммит(ов) в коде после последнего обновления памяти — память могла отстать")
                }
            }

            $dirty = Invoke-Git @('status', '--porcelain', '--', '.project-memory')
            if ($null -ne $dirty -and $dirty.Code -eq 0 -and $dirty.Output) {
                Warn 'в .project-memory есть незакоммиченные изменения (нужен спасательный коммит)'
            }
        }

        $lock = Join-Path (Join-Path $Root '.git') 'ai-start.session.lock'
        if (Test-Path -LiteralPath $lock) {
            Warn 'есть замок сессии (.git/ai-start.session.lock): параллельная сессия или обрыв'
        }
    }
}

# 15. Брошенный L1.
$inProgress = Join-Path $liveDir '.in-progress.md'
if (Test-Path -LiteralPath $inProgress) {
    $ip = Strip-Comments (Read-Text $inProgress)
    if ($ip -match '(?m)^status:\s*open\s*$') {
        $um = [regex]::Match($ip, '(?m)^updated:\s*(\d{4}-\d{2}-\d{2}(?:[ T]\d{2}:\d{2})?)')
        if (-not $um.Success) {
            Warn 'L1 открыт, но поле updated отсутствует или неверно'
        } else {
            try {
                $stamp = $um.Groups[1].Value
                $updatedAt = [datetime]::Parse($stamp, [Globalization.CultureInfo]::InvariantCulture)
                $ageHours = ((Get-Date) - $updatedAt).TotalHours
                if ($ageHours -gt 12) {
                    Warn ("L1 открыт с $stamp (больше 12 часов): похоже на брошенную сессию")
                }
            } catch {
                Warn ('L1: не удалось разобрать updated: ' + $um.Groups[1].Value)
            }
        }
    }
}

# Итог.
Write-Host ''
Write-Host 'ai-start: проверка протокола и памяти'
Write-Host ('  корень: ' + $Root)
if ($version) { Write-Host ('  протокол: ' + $version) }
Write-Host ('  проверок: ' + $script:checked)

if ($script:warnings.Count -gt 0) {
    Write-Host ''
    Write-Host ('Предупреждения (' + $script:warnings.Count + '):')
    foreach ($warning in $script:warnings) { Write-Host ('  - ' + $warning) }
}

if ($script:errors.Count -gt 0) {
    Write-Host ''
    Write-Host ('Ошибки (' + $script:errors.Count + '):')
    foreach ($item in $script:errors) { Write-Host ('  - ' + $item) }
    Write-Host ''
    Write-Host 'FAILED'
    exit 1
}

Write-Host ''
Write-Host 'OK'
exit 0
