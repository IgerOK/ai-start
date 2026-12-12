#requires -Version 5.1
<#
Резервная копия памяти и всей истории репозитория одним файлом git bundle.

Использование:
    pwsh -File scripts/backup-memory.ps1 [-Destination <папка>] [-Keep <N>]

По умолчанию: <домашняя папка>/ai-start-backups, хранить 10 последних копий.
Для офсайта укажите папку облачного диска (OneDrive, Яндекс.Диск, Dropbox).

Восстановление: git clone <файл.bundle> <папка>
Проверка:      git bundle verify <файл.bundle>
#>
[CmdletBinding()]
param(
    [string]$Destination,
    [int]$Keep = 10,
    [string]$Root
)

$ErrorActionPreference = 'Stop'

if (-not $Root) {
    $Root = Split-Path -Parent $PSScriptRoot
}
$Root = (Resolve-Path -LiteralPath $Root).Path

if (-not $Destination) {
    $Destination = Join-Path $HOME 'ai-start-backups'
}
$Destination = [IO.Path]::GetFullPath($Destination)
New-Item -ItemType Directory -Path $Destination -Force | Out-Null

try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$git = Get-Command git -ErrorAction SilentlyContinue
if (-not $git) {
    Write-Host 'backup: git не найден — резервная копия невозможна'
    exit 1
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$bundle = Join-Path $Destination ("ai-start-$stamp.bundle")

function Invoke-GitBundle {
    param([string[]]$Arguments)
    $saved = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & git -C $Root @Arguments 2>$null | Out-Null
    $code = $LASTEXITCODE
    $ErrorActionPreference = $saved
    return $code
}

& git -C $Root bundle create $bundle --all 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Host ('backup: не удалось создать bundle в ' + $bundle)
    exit 1
}

$verifyCode = Invoke-GitBundle @('bundle', 'verify', $bundle)
if ($verifyCode -ne 0) {
    Write-Host ('backup: bundle не прошёл проверку: ' + $bundle)
    exit 1
}

$bundles = @(Get-ChildItem -LiteralPath $Destination -Filter 'ai-start-*.bundle' -File | Sort-Object Name -Descending)
if ($bundles.Count -gt $Keep) {
    $bundles | Select-Object -Skip $Keep | ForEach-Object {
        Remove-Item -LiteralPath $_.FullName -Force
    }
}

$sizeKb = [math]::Round((Get-Item -LiteralPath $bundle).Length / 1KB, 1)
Write-Host ('backup: ' + $bundle + ' (' + $sizeKb + ' КБ)')
Write-Host ('backup: всего копий ' + (Get-ChildItem -LiteralPath $Destination -Filter 'ai-start-*.bundle' -File).Count + ', храним ' + $Keep)
Write-Host ''
Write-Host 'Восстановление:'
Write-Host ('  git clone "' + $bundle + '" <папка>')
Write-Host ('  git bundle verify "' + $bundle + '"')
exit 0
