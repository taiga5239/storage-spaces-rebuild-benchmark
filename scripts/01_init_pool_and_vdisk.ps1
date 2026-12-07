<#
.SYNOPSIS
    Выполняет холодную инициализацию пула Storage Spaces и тома Parity (Fixed).

.DESCRIPTION
    Скрипт полностью деинициализирует существующие дисковые пулы и тома, сбрасывает 
    аллокацию слэбов (Slabs allocation reset) для устранения фрагментации, формирует 
    чистый пул из 4 дисков и разворачивает виртуальный том Parity (3 колонки, Fixed 16GB). 
    В финале выполняется синхронная преаллокация несжимаемого файла нагрузки через DiskSpd.

.PARAMETER PoolName
    Имя создаваемого пула Storage Spaces (по умолчанию: 'HddPool').

.PARAMETER VDiskName
    Имя виртуального диска с контролем четности (по умолчанию: 'HddVDisk').

.PARAMETER DriveLetter
    Буква логического тома в гостевой ОС (по умолчанию: 'T').

.PARAMETER PayloadSizeGB
    Объем эталонного файла данных в гигабайтах (по умолчанию: 8).

.EXAMPLE
    .\01_init_pool_and_vdisk.ps1 -PoolName "HddPool" -PayloadSizeGB 8
    Инициализирует массив HDD и создает 8 ГБ тестовый файл T:\payload.dat.

.NOTES
    Авторы: Купецков К.А., Суровцев Е.А. (РГУ нефти и газа им. И.М. Губкина).
    Требуются повышенные привилегии (Запуск от имени Администратора).
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory=$false)][string]$PoolName = "HddPool",
    [Parameter(Mandatory=$false)][string]$VDiskName = "HddVDisk",
    [Parameter(Mandatory=$false)][string]$DriveLetter = "T",
    [Parameter(Mandatory=$false)][string]$DiskSpdPath = "C:\Tools\diskspd.exe",
    [Parameter(Mandatory=$false)][int]$PayloadSizeGB = 8
)

# 1. Завершение старых процессов и очистка остаточных объектов
Get-Process -Name diskspd -ErrorAction SilentlyContinue | Stop-Process -Force
Get-VirtualDisk -FriendlyName $VDiskName -ErrorAction SilentlyContinue | Remove-VirtualDisk -Confirm:$false
Get-StoragePool -FriendlyName $PoolName -ErrorAction SilentlyContinue | Remove-StoragePool -Confirm:$false

# 2. Выбор 4 неразмеченных дисков
$disks = Get-PhysicalDisk | Where-Object Size -lt 20GB
$disks | Set-PhysicalDisk -Usage AutoSelect
Update-StorageProviderCache

$subsystem = (Get-StorageSubsystem)[0]
$pool = New-StoragePool -FriendlyName $PoolName `
    -StorageSubsystemFriendlyName $subsystem.FriendlyName `
    -PhysicalDisks $disks

# 3. Создание виртуального диска: Parity, 3 Columns, Fixed, 16 GB
$vDisk = New-VirtualDisk -StoragePoolFriendlyName $PoolName `
    -FriendlyName $VDiskName `
    -ResiliencySettingName Parity `
    -NumberOfColumns 3 `
    -PhysicalDiskRedundancy 1 `
    -ProvisioningType Fixed `
    -Size 16GB

# 4. Инициализация и форматирование NTFS
$diskObj = Get-Disk -VirtualDisk $vDisk
$diskObj | Set-Disk -IsOffline $false
$diskObj | Initialize-Disk -PartitionStyle GPT -ErrorAction SilentlyContinue
$part = $diskObj | New-Partition -DriveLetter $DriveLetter -UseMaximumSize
$part | Format-Volume -FileSystem NTFS -NewFileSystemLabel "STORAGE_VOL" -AllocationUnitSize 4096 -Confirm:$false | Out-Null

# 5. Преаллокация несжимаемого тестового файла
$targetFile = "${DriveLetter}:\payload.dat"
& $DiskSpdPath -c"${PayloadSizeGB}G" -d1 $targetFile | Out-Null

Write-Host "Массив и файл полезной нагрузки успешно подготовлены." -ForegroundColor Green