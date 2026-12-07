<#
.SYNOPSIS
    Выполняет аппаратную верификацию избыточности и побитовую сверку хэша SHA-256.

.DESCRIPTION
    Подключает накопитель обратно в пул, запрашивает системные классы WMI/CIM 
    (HealthStatus = Healthy, OperationalStatus = OK, PhysicalDiskRedundancy = 1) 
    и проверяет отсутствие незавершенных фоновых задач StorageJob. 
    Рассчитывает контрольную сумму SHA-256 файла полезной нагрузки после ребилда 
    и сопоставляет её с эталонным хэшем для доказательства отсутствия повреждений данных.

.PARAMETER HashBefore
    Эталонная контрольная сумма SHA-256, рассчитанная до моделирования аварии.

.PARAMETER TargetFile
    Путь к проверяемому файлу данных (по умолчанию: 'T:\payload.dat').

.EXAMPLE
    .\04_verify_data_integrity_sha256.ps1 -HashBefore "551A185FF..."
    Проверяет статус массива и совпадение хэш-суммы после окончания ребилда.

.NOTES
    Реализует требования Microsoft Learn по верификации восстановления отказоустойчивости.
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory=$true)][string]$HashBefore,
    [Parameter(Mandatory=$false)][string]$TargetFile = "T:\payload.dat",
    [Parameter(Mandatory=$false)][string]$VDiskName = "HddVDisk"
)

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host " [04] АППАРАТНАЯ ВЕРИФИКАЦИЯ ИЗБЫТОЧНОСТИ И ЦЕЛОСТНОСТИ" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

# 1. Возврат выпавшего диска в строй
Get-PhysicalDisk | Where-Object OperationalStatus -like "*Lost Communication*" | Set-PhysicalDisk -Usage AutoSelect
Start-Sleep -Seconds 3

# 2. Опрос системных классов по Microsoft Learn
$vdFinal = Get-VirtualDisk -FriendlyName $VDiskName
$activeJobs = Get-StorageJob | Where-Object { $_.JobState -eq "Running" }

# 3. Расчет контрольной суммы после восстановления
$hashAfter = (Get-FileHash -Path $TargetFile -Algorithm SHA256).Hash

$isHashValid = ($HashBefore -eq $hashAfter)
$isStateValid = ($vdFinal.HealthStatus -eq "Healthy") -and 
                ($vdFinal.OperationalStatus -eq "OK") -and 
                ($vdFinal.PhysicalDiskRedundancy -ge 1) -and 
                (-not $activeJobs)

Write-Host "Результаты аппаратного контроля:" -ForegroundColor Gray
Write-Host "  -> HealthStatus           : $($vdFinal.HealthStatus)"
Write-Host "  -> OperationalStatus      : $($vdFinal.OperationalStatus)"
Write-Host "  -> PhysicalDiskRedundancy : $($vdFinal.PhysicalDiskRedundancy)"
Write-Host "  -> Незавершенные задачи   : $(if ($activeJobs) {$activeJobs.Count} else {'0'})"
Write-Host "  -> Хэш SHA-256 совпадает  : $isHashValid"

if ($isStateValid -and $isHashValid) {
    Write-Host "`nСТАТУС: ИЗБЫТОЧНОСТЬ И ЦЕЛОСТНОСТЬ ДАННЫХ ВОССТАНОВЛЕНЫ НА 100%!" -ForegroundColor Green
    return $true
} else {
    Write-Host "`nСТАТУС: ОТКАЗОУСТОЙЧИВОСТЬ НЕ ПОДТВЕРЖДЕНА (ОШИБКА)!" -ForegroundColor Red
    return $false
}