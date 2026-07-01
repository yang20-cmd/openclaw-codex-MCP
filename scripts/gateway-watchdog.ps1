param(
    [int]$Port = 18789,
    [int]$CheckIntervalSeconds = 10,
    [string]$GatewayCmd = "C:\Users\21773\.openclaw\gateway.cmd",
    [string]$LogFile = "C:\Users\21773\.openclaw\logs\gateway-watchdog.log"
)

$ErrorActionPreference = "Stop"
$null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $LogFile)

function Write-Log {
    param([string]$Message)
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Add-Content -Path $LogFile -Value "[$timestamp] $Message"
}

function Test-GatewayListening {
    return [bool](Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue)
}

function Start-Gateway {
    Write-Log "gateway not listening on port $Port; starting $GatewayCmd"
    Start-Process -FilePath $GatewayCmd -WindowStyle Hidden
}

Write-Log "watchdog started on port $Port"

while ($true) {
    try {
        if (-not (Test-GatewayListening)) {
            Start-Gateway
            Start-Sleep -Seconds 15
        }
    } catch {
        Write-Log "watchdog error: $($_.Exception.Message)"
    }

    Start-Sleep -Seconds $CheckIntervalSeconds
}
