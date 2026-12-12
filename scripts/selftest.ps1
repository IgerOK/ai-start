#requires -Version 5.1
<#
Самотест проверки памяти: убеждается, что check-memory.ps1 действительно
ловит поломки, а не просто печатает OK.

Использование:
    pwsh -File scripts/selftest.ps1 [-Root <путь>]

Каждый сценарий: копия репозитория без .git → намеренная поломка →
check-memory.ps1 -SkipGit должен завершиться с ожидаемым кодом.
Нулевой репозиторий не содержит живой памяти: сценарии с живой памятью
сначала разворачивают её из template/ (как это делает init-memory.ps1).

Код возврата: 0 — все сценарии прошли, 1 — есть расхождения.
#>
[CmdletBinding()]
param(
    [string]$Root
)

$ErrorActionPreference = 'Continue'

if (-not $Root) {
    $Root = Split-Path -Parent $PSScriptRoot
}
$Root = (Resolve-Path -LiteralPath $Root).Path

try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$checkPath = Join-Path $PSScriptRoot 'check-memory.ps1'
if (-not (Test-Path -LiteralPath $checkPath)) {
    Write-Host ('selftest: не найден ' + $checkPath)
    exit 1
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
$tmpBase = Join-Path ([IO.Path]::GetTempPath()) ('ai-start-selftest-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $tmpBase -Force | Out-Null

$script:total = 0
$script:failed = 0

function New-Fixture([string]$Name) {
    # Имя сценария может содержать ':' и другие символы, недопустимые в пути,
    # поэтому папка фикстуры называется по номеру сценария.
    $dir = Join-Path $tmpBase ('case-' + $script:total)
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    # Нулевой репозиторий: живая память и корневой указатель не часть шаблона,
    # сценарии с ними создают их сами через Add-LiveMemory.
    Get-ChildItem -LiteralPath $Root -Force | Where-Object {
        $_.Name -ne '.git' -and $_.Name -ne '.project-memory' -and $_.Name -ne 'AGENTS.md'
    } | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $dir -Recurse -Force
    }
    return $dir
}

function Write-Fixture([string]$Path, [string]$Content) {
    [IO.File]::WriteAllText($Path, $Content, $utf8)
}

function Add-FixtureLine([string]$Path, [string]$Line) {
    $text = [IO.File]::ReadAllText($Path)
    Write-Fixture $Path ($text.TrimEnd() + "`n" + $Line + "`n")
}

# Разворачивает живую память так же, как init-memory.ps1: шаблон памяти и
# корневой указатель. Нулевой репозиторий сам живой памяти не содержит.
function Add-LiveMemory([string]$Dir) {
    Copy-Item -LiteralPath (Join-Path $Dir 'template\.project-memory') `
        -Destination (Join-Path $Dir '.project-memory') -Recurse -Force
    Copy-Item -LiteralPath (Join-Path $Dir 'template\AGENTS.md') `
        -Destination (Join-Path $Dir 'AGENTS.md') -Force
}

function Invoke-Check([string]$Dir) {
    $exe = (Get-Process -Id $PID).Path
    $arguments = '-NoProfile'
    if ($PSVersionTable.PSEdition -eq 'Desktop') {
        $arguments += ' -ExecutionPolicy Bypass'
    }
    $arguments += ' -File "' + $checkPath + '" -Root "' + $Dir + '" -SkipGit'

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exe
    $psi.Arguments = $arguments
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $process = [System.Diagnostics.Process]::Start($psi)
    $stdout = $process.StandardOutput.ReadToEnd()
    $stderr = $process.StandardError.ReadToEnd()
    $process.WaitForExit()
    return [pscustomobject]@{
        Code   = $process.ExitCode
        Output = ($stdout + "`n" + $stderr)
    }
}

function Invoke-Scenario([string]$Name, [int]$ExpectedCode, [scriptblock]$Mutate) {
    $script:total++
    $dir = New-Fixture $Name
    & $Mutate $dir
    $result = Invoke-Check $dir
    if ($result.Code -ne $ExpectedCode) {
        $script:failed++
        Write-Host ('FAIL: ' + $Name + ' (ожидался код ' + $ExpectedCode + ', получен ' + $result.Code + ')')
        foreach ($line in ($result.Output -split "`n")) {
            if ($line.Trim()) { Write-Host ('    ' + $line.TrimEnd()) }
        }
    } else {
        Write-Host ('ok: ' + $Name)
    }
}

try {
    Invoke-Scenario 'нулевой репозиторий' 0 {
        param($dir)
    }

    Invoke-Scenario 'развёрнутый проект: живая память и корневой указатель' 0 {
        param($dir)
        Add-LiveMemory $dir
    }

    Invoke-Scenario 'шаблон TASK изменён' 1 {
        param($dir)
        $p = Join-Path $dir 'template\.project-memory\TASK.md'
        Write-Fixture $p (([IO.File]::ReadAllText($p)) -replace 'Статус: idle', 'Статус: active')
    }

    Invoke-Scenario 'в шаблоне SESSIONS есть запись' 1 {
        param($dir)
        $p = Join-Path $dir 'template\.project-memory\SESSIONS.md'
        Add-FixtureLine $p "## 2026-12-01 — тест`n- Запрос: x`n- Готово: x`n- Проверено: x`n- Не готово: x`n- Далее: x"
    }

    Invoke-Scenario 'секрет в памяти' 1 {
        param($dir)
        $p = Join-Path $dir 'template\.project-memory\CONTEXT.md'
        Add-FixtureLine $p 'ghp_abcdefghijklmnopqrstuvwxyz0123456789'
    }

    Invoke-Scenario 'BOM в файле памяти' 1 {
        param($dir)
        Add-LiveMemory $dir
        $p = Join-Path $dir '.project-memory\TASK.md'
        $body = [IO.File]::ReadAllBytes($p)
        $bom = [byte[]](0xEF, 0xBB, 0xBF)
        [IO.File]::WriteAllBytes($p, ($bom + $body))
    }

    Invoke-Scenario 'CRLF в файле памяти' 1 {
        param($dir)
        Add-LiveMemory $dir
        $p = Join-Path $dir '.project-memory\CONTEXT.md'
        $text = [IO.File]::ReadAllText($p)
        Write-Fixture $p ($text.Replace("`n", "`r`n"))
    }

    Invoke-Scenario 'копии протокола различаются' 1 {
        param($dir)
        Add-LiveMemory $dir
        $p = Join-Path $dir '.project-memory\AGENTS.md'
        Add-FixtureLine $p 'лишняя строка'
    }

    Invoke-Scenario 'повторяющийся ID решения' 1 {
        param($dir)
        Add-LiveMemory $dir
        $p = Join-Path $dir '.project-memory\DECISIONS.md'
        Add-FixtureLine $p "## D-001 — дубль`n- Статус: active"
    }

    Invoke-Scenario 'индекс ссылается на несуществующее решение' 1 {
        param($dir)
        Add-LiveMemory $dir
        $p = Join-Path $dir '.project-memory\DECISIONS.md'
        Add-FixtureLine $p '- D-099 — призрак'
    }

    Invoke-Scenario 'SESSIONS не по порядку' 1 {
        param($dir)
        Add-LiveMemory $dir
        $p = Join-Path $dir '.project-memory\SESSIONS.md'
        $new = "## 2026-12-01 — новое`n- Запрос: x`n- Готово: x`n- Проверено: x`n- Не готово: x`n- Далее: x"
        $old = "## 2020-01-01 — старьё`n- Запрос: x`n- Готово: x`n- Проверено: x`n- Не готово: x`n- Далее: x"
        Add-FixtureLine $p $new
        Add-FixtureLine $p $old
    }

    Invoke-Scenario 'неверный статус L1' 1 {
        param($dir)
        Add-LiveMemory $dir
        $p = Join-Path $dir '.project-memory\.in-progress.md'
        Write-Fixture $p (([IO.File]::ReadAllText($p)) -replace 'status: closed', 'status: maybe')
    }

    Invoke-Scenario 'в развёрнутом проекте нет корневого указателя' 1 {
        param($dir)
        Add-LiveMemory $dir
        Remove-Item -LiteralPath (Join-Path $dir 'AGENTS.md') -Force
    }

    Invoke-Scenario 'шаблонный указатель без ссылки на память' 1 {
        param($dir)
        $p = Join-Path $dir 'template\AGENTS.md'
        Write-Fixture $p '# AGENTS.md`n`nПроект работает по протоколу памяти ai-start.`n'
    }

    Invoke-Scenario 'указатель длиннее 25 строк' 1 {
        param($dir)
        $p = Join-Path $dir 'template\AGENTS.md'
        $lines = @('', 'строчка', 'строчка', 'строчка', 'строчка', 'строчка',
            'строчка', 'строчка', 'строчка', 'строчка', 'строчка', 'строчка')
        Add-FixtureLine $p ($lines -join "`n")
    }

    Invoke-Scenario 'нет .gitattributes' 1 {
        param($dir)
        Remove-Item -LiteralPath (Join-Path $dir '.gitattributes') -Force
    }
}
finally {
    Remove-Item -LiteralPath $tmpBase -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
if ($script:failed -gt 0) {
    Write-Host ('selftest: FAILED (' + $script:failed + ' из ' + $script:total + ')')
    exit 1
}
Write-Host ('selftest: OK (' + $script:total + ' сценариев)')
exit 0
