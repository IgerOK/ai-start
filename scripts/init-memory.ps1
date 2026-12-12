#requires -Version 5.1
<#
Идемпотентное развёртывание памяти в проект.

Использование:
    pwsh -File scripts/init-memory.ps1 -Target <папка проекта> [-Force] [-IncludeStart]

Копирует template/.project-memory в <папка проекта>/.project-memory и
указатель template/AGENTS.md в корень проекта (существующий AGENTS.md не
перезаписывается, если отличается).
Сначала копия делается во временную папку, затем переименовывается —
обрыв не оставляет полуразвёрнутую память.
-Force: существующая .project-memory переименовывается в .project-memory.bak-<время>.
-IncludeStart: копирует start.txt в корень проекта, если его там нет.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Target,
    [switch]$Force,
    [switch]$IncludeStart
)

$ErrorActionPreference = 'Stop'

try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$srcRoot = Split-Path -Parent $PSScriptRoot
$source = Join-Path $srcRoot 'template\.project-memory'
if (-not (Test-Path -LiteralPath $source)) {
    Write-Host ('init: не найден шаблон ' + $source)
    exit 1
}

$Target = [IO.Path]::GetFullPath($Target)
if (-not (Test-Path -LiteralPath $Target)) {
    Write-Host ('init: нет целевой папки ' + $Target)
    exit 1
}

$memory = Join-Path $Target '.project-memory'
$staging = Join-Path $Target ('.project-memory.tmp-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

try {
    Copy-Item -LiteralPath $source -Destination $staging -Recurse -Force

    if (Test-Path -LiteralPath $memory) {
        if (-not $Force) {
            Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
            Write-Host ('init: ' + $memory + ' уже существует (используйте -Force)')
            exit 1
        }
        Move-Item -LiteralPath $memory -Destination ($memory + '.bak-' + $stamp)
        Write-Host ('init: старая память сохранена в ' + $memory + '.bak-' + $stamp)
    }

    Move-Item -LiteralPath $staging -Destination $memory
} catch {
    if (Test-Path -LiteralPath $staging) {
        Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
    }
    Write-Host ('init: ошибка развёртывания: ' + $_.Exception.Message)
    exit 1
}

$required = @('AGENTS.md', 'TASK.md', 'QUESTIONS.md', 'CONTEXT.md', 'DECISIONS.md', 'SESSIONS.md', '.in-progress.md')
$missing = @($required | Where-Object { -not (Test-Path -LiteralPath (Join-Path $memory $_)) })
if ($missing.Count -gt 0) {
    Write-Host ('init: после копирования нет файлов: ' + ($missing -join ', '))
    exit 1
}

$agentsSource = Join-Path $srcRoot 'template\AGENTS.md'
$agentsTarget = Join-Path $Target 'AGENTS.md'
if (Test-Path -LiteralPath $agentsSource) {
    if (-not (Test-Path -LiteralPath $agentsTarget)) {
        Copy-Item -LiteralPath $agentsSource -Destination $agentsTarget
        Write-Host ('init: указатель AGENTS.md скопирован в ' + $agentsTarget)
    } else {
        $h1 = (Get-FileHash -LiteralPath $agentsSource -Algorithm SHA256).Hash
        $h2 = (Get-FileHash -LiteralPath $agentsTarget -Algorithm SHA256).Hash
        if ($h1 -eq $h2) {
            Write-Host 'init: корневой AGENTS.md уже на месте'
        } else {
            Write-Host ('init: AGENTS.md уже существует и отличается — не перезаписан (' + $agentsTarget + ')')
        }
    }
}

if ($IncludeStart) {
    $startSource = Join-Path (Split-Path -Parent $PSScriptRoot) 'start.txt'
    $startTarget = Join-Path $Target 'start.txt'
    if ((Test-Path -LiteralPath $startSource) -and -not (Test-Path -LiteralPath $startTarget)) {
        Copy-Item -LiteralPath $startSource -Destination $startTarget
        Write-Host ('init: start.txt скопирован в ' + $startTarget)
    }
}

Write-Host ('init: память развёрнута в ' + $memory)
Write-Host 'Дальше: в чате попросите агента прочитать .project-memory/AGENTS.md'
Write-Host 'и заполнить TASK.md и CONTEXT.md реальным состоянием проекта.'
if ($IncludeStart) {
    Write-Host 'Совет: первое сообщение агенту — «Прочитай start.txt в корне проекта».'
}
exit 0
