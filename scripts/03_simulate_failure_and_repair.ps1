[CmdletBinding()]
param (
    [Parameter(Mandatory=$false)][string]$VDiskName = "HddVDisk"
)

Write-Host "==========================================================" -ForegroundColor Red
Write-Host " [03] ОЖИДАНИЕ АППАРАТНОГО ОТКЛЮЧЕНИЯ НАКОПИТЕЛЯ..." -ForegroundColor Red
Write-Host "==========================================================" -ForegroundColor Red

$vDisk = Get-VirtualDisk -FriendlyName $VDiskName

# 1. Цикл ожидания аппаратного разрыва связи
do {
    Start-Sleep -Milliseconds 100
    $lost = Get-PhysicalDisk | Where-Object { $_.OperationalStatus -like "*Lost Communication*" }
    $degraded = (Get-VirtualDisk -FriendlyName $VDiskName).OperationalStatus -like "*Degraded*"
} while (-not $lost -and -not $degraded)

$t_failure_detected = Get-Date
[console]::beep(1500, 400)
Write-Host ">>> Обрыв связи зафиксирован (Lost Communication) <<<" -ForegroundColor Magenta

# 2. Пауза фиксации деградации ядром
Start-Sleep -Seconds 3

# 3. Перевод в Retired по регламенту Microsoft и старт ребилда
$t_repair_command = Get-Date
Get-PhysicalDisk | Where-Object { $_.OperationalStatus -like "*Lost Communication*" } | Set-PhysicalDisk -Usage Retired -ErrorAction SilentlyContinue

$null = Repair-VirtualDisk -FriendlyName $VDiskName -AsJob

# 4. Ожидание перехода задачи в статус Running
$job = $null
$timeoutMs = 0
do {
    Start-Sleep -Milliseconds 200
    $timeoutMs += 200
    $job = Get-StorageJob | Where-Object { 
        ($_.Name -like "*Repair*" -or $_.Name -like "*Regen*") -and 
        $_.JobState -eq "Running" 
    }
} while (-not $job -and $timeoutMs -lt 45000)

if (-not $job) { throw "Критическая ошибка: Задача ребилда не перешла в статус Running!" }
$t_storagejob_running = Get-Date

Write-Host "Регенерация избыточности запущена в ядре ОС." -ForegroundColor Green

# Возврат полученных меток времени
return [PSCustomObject]@{
    TimeFailureDetected = $t_failure_detected
    TimeRepairCommand   = $t_repair_command
    TimeStorageRunning  = $t_storagejob_running
    StorageJobObject    = $job
}