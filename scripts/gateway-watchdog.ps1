param(
    [int]$Port = 18789,
    [int]$CheckIntervalSeconds = 10,
    [string]$GatewayCmd = "C:\Users\21773\.openclaw\gateway.cmd",
    [string]$LogFile = "C:\Users\21773\.openclaw\logs\gateway-watchdog.log",
    [int]$StartCooldownSeconds = 30,
    [int]$ProcessStartWaitSeconds = 5
)

# Keep the watchdog alive through transient failures.
$null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $LogFile)

function Write-Log {
    param([string]$Message)
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Add-Content -Path $LogFile -Value "[$timestamp] $Message"
}

function Test-GatewayRunning {
    try {
        $procs = Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue
        foreach ($p in $procs) {
            try {
                $cmd = $p.CommandLine
                if ($cmd -match "openclaw.*gateway") {
                    return $true
                }
            } catch { }
        }
    } catch { }
    return $false
}

function Test-GatewayListening {
    try {
        $conn = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
        return ($null -ne $conn)
    } catch {
        return $false
    }
}

function Start-Gateway {
    # Skip if we started too recently.
    $cooldownFile = "C:\Users\21773\.openclaw\logs\gateway-watchdog-last-start.txt"
    if (Test-Path $cooldownFile) {
        try {
            $lastStart = [datetime]::ParseExact((Get-Content $cooldownFile -Raw).Trim(), "yyyy-MM-dd HH:mm:ss", $null)
            $elapsed = (Get-Date) - $lastStart
            if ($elapsed.TotalSeconds -lt $StartCooldownSeconds) {
                Write-Log "cooldown: last start $($elapsed.TotalSeconds)s ago, min $StartCooldownSeconds s; skipping"
                return $false
            }
        } catch { }
    }

    # Skip if the gateway process is already alive.
    if (Test-GatewayRunning) {
        Write-Log "gateway node process already running; skipping start"
        return $false
    }

    Write-Log "gateway not listening on port $Port and no node process found; starting $GatewayCmd"
    Start-Process -FilePath $GatewayCmd -WindowStyle Hidden

    (Get-Date).ToString("yyyy-MM-dd HH:mm:ss") | Out-File -FilePath $cooldownFile -Encoding utf8

    Start-Sleep -Seconds $ProcessStartWaitSeconds
    return $true
}

Write-Log "watchdog started on port $Port (interval=${CheckIntervalSeconds}s, cooldown=${StartCooldownSeconds}s)"

$consecutiveFails = 0
$maxConsecutiveFails = 6

while ($true) {
    try {
        if (-not (Test-GatewayListening)) {
            $consecutiveFails++
            $started = Start-Gateway
            if (-not $started) {
                $consecutiveFails = [Math]::Max(0, $consecutiveFails - 1)
            }
            if ($consecutiveFails -ge $maxConsecutiveFails) {
                Write-Log "ALERT: $consecutiveFails consecutive checks without gateway listening"
                $consecutiveFails = 0
            }
        } else {
            $consecutiveFails = 0
        }
    } catch {
        Write-Log "watchdog error: $($_.Exception.Message)"
    }

    Start-Sleep -Seconds $CheckIntervalSeconds
}
