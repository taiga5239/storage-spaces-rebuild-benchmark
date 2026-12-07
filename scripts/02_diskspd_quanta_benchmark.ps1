<#
.SYNOPSIS
    Генерирует дискретный квант нагрузки I/O и рассчитывает перцентили задержки.

.DESCRIPTION
    Запускает утилиту Microsoft DiskSpd v2.3 в строгом режиме Direct I/O (флаг -h, 
    без кэширования ОС) и подавляет фазы прогрева (-W0 -C0) для устранения временных 
    противоречий. Парсит текстовый отчет утилиты и возвращает объект с истинными 
    перцентилями задержки (p50, p95_Read, p95_Write, p95_Total, p99_Total).

.PARAMETER TargetFile
    Путь к тестовому файлу полезной нагрузки (по умолчанию: 'T:\payload.dat').

.PARAMETER DurationSec
    Длительность измерительного кванта в секундах (по умолчанию: 15).

.PARAMETER OutputPath
    Путь к файлу промежуточного текстового отчета DiskSpd.

.EXAMPLE
    $metrics = .\02_diskspd_quanta_benchmark.ps1 -DurationSec 15
    Запускает 15-секундный квант и возвращает метрики задержки.

.NOTES
    Использует профиль нагрузки: 8КБ, Random, 70% Read / 30% Write, QD=2, 1 поток.
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory=$false)][string]$TargetFile = "T:\payload.dat",
    [Parameter(Mandatory=$false)][int]$DurationSec = 15,
    [Parameter(Mandatory=$false)][string]$OutputPath = "C:\Tools\report_output.txt",
    [Parameter(Mandatory=$false)][string]$DiskSpdPath = "C:\Tools\diskspd.exe"
)

function Parse-DiskSpdOutput($path) {
    if (-not (Test-Path $path)) { return $null }
    $content = Get-Content $path
    
    $line50 = ($content | Select-String "^\s*50th").Line
    $line95 = ($content | Select-String "^\s*95th").Line
    $line99 = ($content | Select-String "^\s*99th").Line
    
    if (-not $line50 -or -not $line95 -or -not $line99) { return $null }
    
    return [PSCustomObject]@{
        P50_Total  = [double]($line50 -split '\|')[3].Trim()
        P95_Read   = [double]($line95 -split '\|')[1].Trim()
        P95_Write  = [double]($line95 -split '\|')[2].Trim()
        P95_Total  = [double]($line95 -split '\|')[3].Trim()
        P99_Total  = [double]($line99 -split '\|')[3].Trim()
    }
}

# Строка аргументов: 8КБ блок, Random, 70/30, QD=2, 1 поток, Direct I/O, без прогрева
$CommonArgs = "-b8K -r -w30 -o2 -t1 -h -L -W0 -C0"

$proc = Start-Process -FilePath $DiskSpdPath `
    -ArgumentList "$CommonArgs -d$DurationSec `"$TargetFile`"" `
    -RedirectStandardOutput $OutputPath -PassThru -WindowStyle Minimized
$proc | Wait-Process

# Возврат распарсенных метрик
return (Parse-DiskSpdOutput $OutputPath)