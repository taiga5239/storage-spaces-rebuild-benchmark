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